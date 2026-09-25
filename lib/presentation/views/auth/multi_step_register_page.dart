import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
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
  late int _currentStep; // 0 = account, 1 = identity, 2 = safety profile
  int get _firstStep => widget.profileCompletionOnly ? 1 : 0;
  int get _totalSteps => widget.profileCompletionOnly ? 2 : 3;

  final _formKeyStep1 = GlobalKey<FormState>();
  final _formKeyStep2 = GlobalKey<FormState>();

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _fullNameController = TextEditingController();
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
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('user_full_name', _fullNameController.text.trim());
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
  }

  Future<void> _completeRegistration() async {
    try {
      if (!widget.profileCompletionOnly) {
        await context.read<AuthCubit>().register(
          _emailController.text.trim(),
          _passwordController.text.trim(),
        );
      }
      await _persistProfile();

      if (mounted) {
        showCustomSnackbar(
          context,
          'Welcome to Vanguard! Stay safe.',
          isError: false,
        );
        context.go('/home');
      }
    } catch (e) {
      if (mounted) showCustomSnackbar(context, e.toString(), isError: true);
    }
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
                const SizedBox(height: 40),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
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
        );
      case 1:
        return RegisterStepIdentity(
          formKey: _formKeyStep2,
          fullNameController: _fullNameController,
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
