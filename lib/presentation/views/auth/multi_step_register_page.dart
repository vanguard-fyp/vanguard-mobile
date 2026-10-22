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
import 'package:vanguard_mobile/presentation/widgets/paint/rising_water.dart';
import 'package:vanguard_mobile/presentation/widgets/paint/wave_painter.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/snackbar_utility.dart';

/// Multi-step registration that keeps the original register visual shell
/// (top wave, floating bubble, logo, "Create Account" script heading) while
/// walking the user through short steps: account → about you → emergency
/// contact → health & mobility.
///
/// No step has more than three inputs, so the Continue button stays on screen
/// even while validation messages are showing. The full brand header is shown
/// on the first step only; later steps use a compact title + progress header.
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
  // ── Animation: the brand band eases in once on open ────────────────────────
  late final AnimationController _bandController;

  // ── Steps ──────────────────────────────────────────────────────────────────
  bool _isGoogleSignUp = false;
  // 0 = account, 1 = about you, 2 = emergency contact, 3 = health & mobility
  late int _currentStep;
  static const int _lastStep = 3;
  int get _firstStep =>
      (widget.profileCompletionOnly || _isGoogleSignUp) ? 1 : 0;
  int get _totalSteps => _lastStep - _firstStep + 1;

  /// Title and one-line purpose per step.
  static const List<(String, String)> _stepCopy = [
    ('Create Account', 'Join Vanguard for alerts and help when it matters.'),
    ('About you', 'So rescue teams can reach and identify you.'),
    ('Emergency contact', 'The person we call on your behalf in an emergency.'),
    ('Health & mobility', 'Helps responders prepare before they reach you.'),
  ];

  final _formKeys = List.generate(3, (_) => GlobalKey<FormState>());

  /// Steps whose form was submitted once with errors: from then on errors
  /// update as the user types, so they disappear as soon as they are fixed.
  final Set<int> _attempted = {};

  /// Bottom edge (global y) of the current step's content, measured after
  /// layout, so the water never rises over the form.
  final _contentKey = GlobalKey();
  double? _contentBottom;

  void _measureContent(Duration _) {
    if (!mounted) return;
    final box = _contentKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final bottom = box.localToGlobal(Offset(0, box.size.height)).dy;
    if (_contentBottom == null || (bottom - _contentBottom!).abs() > 2) {
      setState(() => _contentBottom = bottom);
    }
  }

  /// Water height: rises with each step, but stays just below the content.
  double _waterHeight(double screenH) {
    final level = (_currentStep - _firstStep + 1) / _totalSteps;
    final wanted = screenH * (0.10 + 0.22 * level);
    final room = _contentBottom == null
        ? wanted
        : screenH - _contentBottom! - 16;
    return wanted.clamp(screenH * 0.08, room.clamp(screenH * 0.08, wanted));
  }

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _fullNameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emergencyNameController = TextEditingController();
  final _emergencyPhoneController = TextEditingController();

  String? _emergencyRelationship;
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

    _bandController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    )..forward();
  }

  @override
  void dispose() {
    _bandController.dispose();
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
  bool get _isLastStep => _currentStep == _lastStep;

  AutovalidateMode _validateModeFor(int step) => _attempted.contains(step)
      ? AutovalidateMode.onUserInteraction
      : AutovalidateMode.disabled;

  void _goToNextStep() {
    if (_currentStep < _formKeys.length) {
      final form = _formKeys[_currentStep].currentState;
      if (form != null && !form.validate()) {
        setState(() => _attempted.add(_currentStep));
        return;
      }
    }
    if (_isLastStep) {
      _completeRegistration();
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _currentStep += 1);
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
          bloodType: _selectedBloodGroup == 'Unknown'
              ? ''
              : _selectedBloodGroup,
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
            relationship: _emergencyRelationship ?? 'Emergency Contact',
          ),
        );
      } catch (e) {
        //
      }
    }
  }

  Future<void> _handleGoogleSignIn() async {
    try {
      final user = await context.read<AuthCubit>().signInWithGoogle(
        isSignUp: true,
      );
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
          _currentStep = 1; // Advance directly to the About-you step
        });
      } else {
        // Existing user - already registered
        showCustomSnackbar(
          context,
          'Welcome back! Logging in...',
          isError: false,
        );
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
          widget.profileCompletionOnly || _isGoogleSignUp || (user != null);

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
          final updatedUser = authCubit.state.user?.copyWith(status: 'Active');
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
    if (raw.contains('invalid email') ||
        raw.contains('unable to validate email')) {
      return 'Please enter a valid email address.';
    }
    if (raw.startsWith('exception: ')) {
      return e.toString().replaceFirst(
        RegExp(r'^Exception:\s*', caseSensitive: false),
        '',
      );
    }
    return 'Registration failed. Please try again.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).colorScheme;
    final isLoading = context.watch<AuthCubit>().state.isLoading;
    final (title, purpose) = _stepCopy[_currentStep];
    // Re-measure after every layout (step change, errors appearing).
    WidgetsBinding.instance.addPostFrameCallback(_measureContent);

    return PopScope(
      // System back walks back through the steps before leaving sign-up.
      canPop: _isFirstStep,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !isLoading) _goBackOneStep();
      },
      child: Scaffold(
        body: Stack(
          children: [
            // The water rises a little with every step: the progress
            // indicator, and it fills the space above the buttons.
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: RisingWater(
                height: _waterHeight(MediaQuery.sizeOf(context).height),
                color: theme.primary.withValues(alpha: 0.16),
              ),
            ),
            Column(
              children: [
                _buildBand(theme, isLoading),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                    child: KeyedSubtree(
                      key: _contentKey,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        switchInCurve: Curves.easeOutCubic,
                        child: Column(
                          key: ValueKey(_currentStep),
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              title,
                              style: GoogleFonts.outfit(
                                fontSize: 26,
                                height: 1.2,
                                fontWeight: FontWeight.w700,
                                color: theme.onSurface,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              purpose,
                              style: GoogleFonts.nunito(
                                fontSize: 14,
                                height: 1.4,
                                color: theme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 24),
                            _buildStep(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                _buildActions(theme, isLoading),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// The brand wave across the top of every step, with a slim row on it:
  /// the logo (first step) or back (later steps), segmented progress, "2 / 4".
  Widget _buildBand(ColorScheme theme, bool isLoading) {
    final visibleIndex = _currentStep - _firstStep;
    final topInset = MediaQuery.paddingOf(context).top;
    final fade = CurvedAnimation(
      parent: _bandController,
      curve: Curves.easeOutCubic,
    );

    return SizedBox(
      height: topInset + 128,
      child: Stack(
        children: [
          Positioned.fill(
            child: FadeTransition(
              opacity: fade,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0, -0.15),
                  end: Offset.zero,
                ).animate(fade),
                child: CustomPaint(
                  painter: WavePainter(
                    theme.secondary.withValues(alpha: 0.2),
                    false,
                  ),
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.fromLTRB(20, topInset + 8, 20, 0),
            child: SizedBox(
              height: 40,
              child: Row(
                children: [
                  if (_isFirstStep)
                    Image.asset(
                      'assets/logo/vanguard_512_logo.png',
                      width: 32,
                      height: 32,
                      fit: BoxFit.contain,
                    )
                  else
                    Material(
                      color: theme.surface,
                      shape: CircleBorder(
                        side: BorderSide(
                          color: theme.outlineVariant.withValues(alpha: 0.5),
                        ),
                      ),
                      child: InkWell(
                        customBorder: const CircleBorder(),
                        onTap: isLoading ? null : _goBackOneStep,
                        child: SizedBox(
                          width: 40,
                          height: 40,
                          child: Icon(
                            Icons.arrow_back_rounded,
                            size: 20,
                            color: theme.onSurface,
                            semanticLabel: 'Back',
                          ),
                        ),
                      ),
                    ),
                  const Spacer(),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: Container(
                      key: ValueKey(visibleIndex),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: theme.surface.withValues(alpha: 0.8),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: theme.outlineVariant.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Text(
                        'Step ${visibleIndex + 1} of $_totalSteps',
                        style: GoogleFonts.nunito(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: theme.primary,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStep() {
    switch (_currentStep) {
      case 0:
        return RegisterStepAccount(
          formKey: _formKeys[0],
          emailController: _emailController,
          passwordController: _passwordController,
          confirmPasswordController: _confirmPasswordController,
          autovalidateMode: _validateModeFor(0),
          onSubmit: _goToNextStep,
        );
      case 1:
        return RegisterStepIdentity(
          formKey: _formKeys[1],
          fullNameController: _fullNameController,
          phoneController: _phoneController,
          autovalidateMode: _validateModeFor(1),
          onSubmit: _goToNextStep,
        );
      case 2:
        return RegisterStepEmergency(
          formKey: _formKeys[2],
          nameController: _emergencyNameController,
          phoneController: _emergencyPhoneController,
          relationship: _emergencyRelationship,
          onRelationshipChanged: (r) =>
              setState(() => _emergencyRelationship = r),
          autovalidateMode: _validateModeFor(2),
          onSubmit: _goToNextStep,
        );
      case 3:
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

  /// Pinned bottom area: the primary action always stays on screen. On the
  /// first step the alternatives follow it (Google, then the login link).
  Widget _buildActions(ColorScheme theme, bool isLoading) {
    final showAlternatives = _currentStep == 0;
    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: double.infinity,
              child: PrimaryButton(
                btnText: _isLastStep ? 'Create My Account' : 'Continue',
                onPressed: _goToNextStep,
                isLoading: isLoading,
              ),
            ),
            if (showAlternatives) ...[
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Divider(
                      color: theme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: Text(
                      'or',
                      style: GoogleFonts.nunito(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: theme.onSurfaceVariant,
                      ),
                    ),
                  ),
                  Expanded(
                    child: Divider(
                      color: theme.outlineVariant.withValues(alpha: 0.5),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  icon: Image.asset(
                    'assets/logo/google_logo.png',
                    width: 20,
                    height: 20,
                  ),
                  label: const Text(
                    'Continue with Google',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                  ),
                  onPressed: isLoading ? null : _handleGoogleSignIn,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: theme.onSurface,
                    backgroundColor: theme.surface,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    side: BorderSide(
                      color: theme.outlineVariant.withValues(alpha: 0.6),
                    ),
                  ),
                ),
              ),
              if (!widget.profileCompletionOnly) ...[
                const SizedBox(height: 10),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      'Already have an account? ',
                      style: TextStyle(color: theme.onSurfaceVariant),
                    ),
                    GestureDetector(
                      onTap: () => context.go('/login'),
                      child: Text(
                        'Log in',
                        style: TextStyle(
                          color: theme.primary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}
