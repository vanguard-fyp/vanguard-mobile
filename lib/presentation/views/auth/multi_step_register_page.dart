import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/domain/emergency_contact/emergency_contacts_cubit.dart';
import 'package:vanguard_mobile/data/model/emergency_contact/emergency_contact.dart';
import 'package:vanguard_mobile/data/model/user/medical_info.dart';
import 'package:vanguard_mobile/data/service/user/medical_info_store.dart';
import 'package:vanguard_mobile/presentation/widgets/auth/register_step_account.dart';
import 'package:vanguard_mobile/presentation/widgets/auth/register_step_identity.dart';
import 'package:vanguard_mobile/presentation/widgets/auth/register_step_safety.dart';
import 'package:vanguard_mobile/presentation/widgets/buttons/primary_button.dart';
import 'package:vanguard_mobile/presentation/widgets/paint/wave_painter.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/snackbar_utility.dart';

/// Multi-step registration that keeps the original register visual shell
/// (top wave, floating bubble, logo, "Create Account" script heading) while
/// walking the user through: account → identity + emergency contact → safety
/// profile.
///
/// Each step is an extracted reusable widget (see `widgets/auth/`) built on the
/// standardized [CustomInputField] and [PrimaryButton].
///
/// When [profileCompletionOnly] is true (e.g. after a Google sign-in), the
/// email/password step is skipped and the user only completes the medical +
/// emergency-contact profile.
class MultiStepRegisterPage extends StatefulWidget {
  const MultiStepRegisterPage({
    super.key,
    this.profileCompletionOnly = false,
    this.prefilledName,
  });

  final bool profileCompletionOnly;
  final String? prefilledName;

  @override
  State<MultiStepRegisterPage> createState() => _MultiStepRegisterPageState();
}

class _MultiStepRegisterPageState extends State<MultiStepRegisterPage>
    with TickerProviderStateMixin {
  // ── Animation (original shell) ──────────────────────────────────────────────
  late final AnimationController _waveController;
  late final AnimationController _bubbleController;
  late final Animation<double> _waveOpacity;
  late final Animation<Offset> _waveSlide;
  late final Animation<double> _waveFloat;
  late final Animation<double> _bubbleFloat;

  // ── Steps ──────────────────────────────────────────────────────────────────
  bool _isGoogleSignUp = false;
  late int _currentStep; // 0 = account, 1 = identity, 2 = safety profile
  int get _firstStep => (widget.profileCompletionOnly || _isGoogleSignUp) ? 1 : 0;
  int get _totalSteps => (widget.profileCompletionOnly || _isGoogleSignUp) ? 2 : 3;

  final _formKeyStep1 = GlobalKey<FormState>();
  final _formKeyStep2 = GlobalKey<FormState>();

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _fullNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emergencyNameController = TextEditingController();
  final _emergencyPhoneController = TextEditingController();

  String _selectedBloodGroup = 'O+';
  bool _requiresMobilityAssistance = false;

  static const List<String> _bloodGroups = [
    'A+',
    'A-',
    'B+',
    'B-',
    'AB+',
    'AB-',
    'O+',
    'O-',
    'Unknown',
  ];

  @override
  void initState() {
    super.initState();
    _currentStep = _firstStep;
    if (widget.prefilledName != null) {
      _fullNameController.text = widget.prefilledName!;
    }

    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..forward();
    _waveOpacity = Tween<double>(
      begin: 0,
      end: 1,
    ).animate(CurvedAnimation(parent: _waveController, curve: Curves.easeOut));
    _waveSlide = Tween<Offset>(begin: const Offset(0, -0.2), end: Offset.zero)
        .animate(
          CurvedAnimation(parent: _waveController, curve: Curves.easeOutCubic),
        );
    _waveFloat = Tween<double>(begin: 0, end: 12).animate(
      CurvedAnimation(parent: _waveController, curve: Curves.easeInOut),
    );

    _bubbleController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat(reverse: true);
    _bubbleFloat = Tween<double>(begin: 0, end: 20).animate(
      CurvedAnimation(parent: _bubbleController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _waveController.dispose();
    _bubbleController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _fullNameController.dispose();
    _phoneController.dispose();
    _emergencyNameController.dispose();
    _emergencyPhoneController.dispose();
    super.dispose();
  }

  bool get _isFirstStep => _currentStep == _firstStep;
  bool get _isLastStep => _currentStep == 2;

  void _goToNextStep() {
    if (_currentStep == 0) {
      if (!_formKeyStep1.currentState!.validate()) return;
      setState(() => _currentStep = 1);
    } else if (_currentStep == 1) {
      if (!_formKeyStep2.currentState!.validate()) return;
      setState(() => _currentStep = 2);
    } else {
      _completeRegistration();
    }
  }

  void _goBackOneStep() {
    if (_currentStep > _firstStep) {
      setState(() => _currentStep -= 1);
    }
  }

  Future<void> _persistProfile() async {
    // Capture cubit reference before any async gaps to satisfy
    // use_build_context_synchronously and ensure it is always available.
    final ecCubit = context.read<EmergencyContactsCubit>();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_full_name', _fullNameController.text.trim());
    await prefs.setString('user_phone_number', _phoneController.text.trim());
    await prefs.setString(
      'emergency_contact_name',
      _emergencyNameController.text.trim(),
    );
    await prefs.setString(
      'emergency_contact_phone',
      _emergencyPhoneController.text.trim(),
    );
    await prefs.setString('user_blood_group', _selectedBloodGroup);
    await prefs.setBool(
      'user_requires_mobility_assistance',
      _requiresMobilityAssistance,
    );

    // Persist the medical profile locally (Medical Info quick action reads
    // MedicalInfoStore, not the loose keys above).
    try {
      await MedicalInfoStore.save(
        MedicalInfo(
          fullName: _fullNameController.text.trim(),
          bloodType: _selectedBloodGroup == 'Unknown' ? '' : _selectedBloodGroup,
          emergencyNote: _requiresMobilityAssistance
              ? 'Requires mobility assistance.'
              : '',
          conditions: _requiresMobilityAssistance
              ? 'Mobility assistance required'
              : '',
        ),
      );
    } catch (e) {
      //
    }

    // Persist the registered emergency contact locally so it appears under
    // "Personal SOS Contacts" on the emergency contacts page.
    final ecName = _emergencyNameController.text.trim();
    final ecPhone = _emergencyPhoneController.text.trim();
    if (ecName.isNotEmpty && ecPhone.isNotEmpty) {
      try {
        // Use the pre-captured cubit — safe across async gaps.
        await ecCubit.addContact(
          EmergencyContact(
            id: '',
            name: ecName,
            phoneNumber: ecPhone,
            relationship: 'Emergency Contact',
          ),
        );
      } catch (e) {
        //
      }
    }
  }

  Future<void> _handleGoogleSignIn() async {
    try {
      final user = await context.read<AuthCubit>().signInWithGoogle(isSignUp: true);
      if (!mounted) return;
      if (user == null) return; // user cancelled

      if (user.status == 'new_google') {
        // User needs to complete safety profile
        setState(() {
          _isGoogleSignUp = true;
          if ((user.displayName ?? '').isNotEmpty) {
            _fullNameController.text = user.displayName!;
          }
          if (user.email.isNotEmpty) {
            _emailController.text = user.email;
          }
          _currentStep = 1; // Advance directly to Identity step
        });
      } else {
        // Existing user - already registered
        showCustomSnackbar(context, 'Welcome back! Logging in...', isError: false);
        context.go('/home');
      }
    } catch (e) {
      if (!mounted) return;
      showCustomSnackbar(context, _friendlyRegisterError(e), isError: true);
    }
  }

  Future<void> _completeRegistration() async {
    final authCubit = context.read<AuthCubit>();
    try {
      // 1. Save local profile and emergency contacts
      await _persistProfile();

      final user = authCubit.state.user;
      final isGoogleAuthUser =
          widget.profileCompletionOnly ||
          _isGoogleSignUp ||
          (user != null);

      if (!isGoogleAuthUser) {
        // Normal Email & Password registration
        await authCubit.register(
          _emailController.text.trim(),
          _passwordController.text.trim(),
          name: _fullNameController.text.trim(),
          phone: _phoneController.text.trim(),
        );
      } else {
        // Complete profile for Google / OAuth user
        final name = _fullNameController.text.trim();
        final phone = _phoneController.text.trim();
        if (user != null) {
          // Update profile attributes in Supabase
          await authCubit.updateProfile(name: name, phone: phone);
          final updatedUser =
              authCubit.state.user?.copyWith(status: 'Active');
          if (updatedUser != null) {
            authCubit.updateUser(updatedUser);
          }
        }
      }

      if (mounted) {
        showCustomSnackbar(
          context,
          'Account created successfully! Welcome to Vanguard.',
          isError: false,
        );
        context.go('/home');
      }
    } catch (e) {
      if (mounted) {
        showCustomSnackbar(context, _friendlyRegisterError(e), isError: true);
      }
    }
  }

  /// Converts raw registration exceptions into user-friendly messages.
  static String _friendlyRegisterError(Object e) {
    if (e is AuthException) {
      final msg = e.message.toLowerCase();
      if (msg.contains('already registered') ||
          msg.contains('already exists') ||
          msg.contains('duplicate') ||
          msg.contains('user_already_exists') ||
          msg.contains('email_exists')) {
        return 'An account with this email already exists. Try signing in instead.';
      }
      return e.message;
    }
    final raw = e.toString().toLowerCase();
    if (raw.contains('already registered') ||
        raw.contains('already exists') ||
        raw.contains('duplicate') ||
        raw.contains('unique constraint') ||
        raw.contains('user_already_exists') ||
        raw.contains('email_exists') ||
        raw.contains('email already in use') ||
        raw.contains('email already registered')) {
      return 'An account with this email already exists. Try signing in instead.';
    }
    if (raw.contains('network') ||
        raw.contains('socket') ||
        raw.contains('connection') ||
        raw.contains('timeout')) {
      return 'No internet connection. Please check your network and try again.';
    }
    if (raw.contains('weak password') ||
        raw.contains('password should be') ||
        raw.contains('password must be')) {
      return 'Your password is too weak. Use at least 8 characters with letters and numbers.';
    }
    if (raw.contains('invalid email') || raw.contains('unable to validate email')) {
      return 'Please enter a valid email address.';
    }
    if (raw.startsWith('exception: ')) {
      return e.toString().replaceFirst(RegExp(r'^Exception:\s*', caseSensitive: false), '');
    }
    return 'Registration failed. Please try again.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).colorScheme;
    final authState = context.watch<AuthCubit>().state;
    final isLoading = authState.isLoading;

    return Scaffold(
      body: Stack(
        children: [
          // Top wave (original shell)
          AnimatedBuilder(
            animation: _waveController,
            builder: (context, child) => Positioned(
              top: -_waveFloat.value,
              left: 0,
              right: 0,
              child: SlideTransition(
                position: _waveSlide,
                child: FadeTransition(opacity: _waveOpacity, child: child!),
              ),
            ),
            child: SizedBox(
              height: 200,
              child: CustomPaint(
                painter: WavePainter(
                  theme.secondary.withValues(alpha: 0.2),
                  false,
                ),
              ),
            ),
          ),

          // Floating bubble (original shell)
          AnimatedBuilder(
            animation: _bubbleFloat,
            builder: (context, child) => Positioned(
              bottom: -100 + _bubbleFloat.value,
              left: -100,
              child: child!,
            ),
            child: Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: theme.secondary.withValues(alpha: 0.12),
              ),
            ),
          ),

          SafeArea(
            child: Column(
              children: [
                _buildHeader(theme),
                const SizedBox(height: 25),
                _buildProgress(theme),
                const SizedBox(height: 20),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 5),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: _buildStep(),
                    ),
                  ),
                ),
                _buildActions(theme, isLoading),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildHeader(ColorScheme theme) {
    final subtitle = widget.profileCompletionOnly
        ? 'Complete your safety profile'
        : 'Join Vanguard and get started';
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 0),
      child: Column(
        children: [
          Image.asset(
            'assets/logo/vanguard_512_logo.png',
            fit: BoxFit.contain,
            height: 100,
          ),
          Text(
            'Create Account',
            style: TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.bold,
              fontFamily: GoogleFonts.dancingScript().fontFamily,
              color: theme.onSurface,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: GoogleFonts.nunito(
              fontSize: 13,
              color: theme.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildProgress(ColorScheme theme) {
    final visibleIndex = _currentStep - _firstStep;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
      child: Row(
        children: List.generate(_totalSteps, (i) {
          final done = i <= visibleIndex;
          return Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              height: 5,
              margin: EdgeInsets.only(right: i < _totalSteps - 1 ? 6 : 0),
              decoration: BoxDecoration(
                color: done
                    ? theme.primary
                    : theme.outlineVariant.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildStep() {
    switch (_currentStep) {
      case 0:
        return RegisterStepAccount(
          formKey: _formKeyStep1,
          emailController: _emailController,
          passwordController: _passwordController,
          confirmPasswordController: _confirmPasswordController,
          onGoogleSignIn: _handleGoogleSignIn,
        );
      case 1:
        return RegisterStepIdentity(
          formKey: _formKeyStep2,
          fullNameController: _fullNameController,
          phoneController: _phoneController,
          emergencyNameController: _emergencyNameController,
          emergencyPhoneController: _emergencyPhoneController,
        );
      case 2:
        return RegisterStepSafety(
          bloodGroups: _bloodGroups,
          selectedBloodGroup: _selectedBloodGroup,
          onBloodGroupChanged: (bg) => setState(() => _selectedBloodGroup = bg),
          requiresMobilityAssistance: _requiresMobilityAssistance,
          onMobilityChanged: (v) =>
              setState(() => _requiresMobilityAssistance = v),
        );
      default:
        return const SizedBox();
    }
  }

  Widget _buildActions(ColorScheme theme, bool isLoading) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 20),
      child: Column(
        children: [
          Row(
            children: [
              if (!_isFirstStep) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: isLoading ? null : _goBackOneStep,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: theme.onSurface,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      side: BorderSide(
                        color: theme.outlineVariant.withValues(alpha: 0.5),
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: Text(
                      'Back',
                      style: GoogleFonts.outfit(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: PrimaryButton(
                  btnText: _isLastStep ? 'Create My Account' : 'Continue',
                  onPressed: _goToNextStep,
                  isLoading: isLoading,
                ),
              ),
            ],
          ),
          if (_isFirstStep && !widget.profileCompletionOnly) ...[
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Text("Already have an account? "),
                GestureDetector(
                  onTap: () => context.go('/login'),
                  child: const Text(
                    "Login",
                    style: TextStyle(
                      color: Colors.blue,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
