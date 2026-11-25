import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:vanguard_mobile/data/service/auth/mfa_exception.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/buttons/primary_button.dart';
import 'package:vanguard_mobile/presentation/widgets/inputs/custom_input_field.dart';
import 'package:vanguard_mobile/presentation/widgets/paint/wave_painter.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/snackbar_utility.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> with TickerProviderStateMixin {
  late AnimationController _waveController;
  late AnimationController _bubbleController;

  late Animation<double> _waveOpacity;
  late Animation<Offset> _waveSlide;
  late Animation<double> _waveFloat;

  late Animation<double> _bubbleFloat;

  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  final bool _obscurePassword = true;

  void navSignUp() {
    context.go('/register');
  }

  @override
  void initState() {
    super.initState();

    // Wave controller
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );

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

    _waveController.forward();

    // Bubble controller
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
    super.dispose();
  }

  void _login() async {
    if (!_formKey.currentState!.validate()) return;

    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    try {
      await context.read<AuthCubit>().login(email, password);
      if (!mounted) return;
      context.read<AuthCubit>().setMfaFactor(null);
      showCustomSnackbar(context, 'Login successful!', isError: false);
      context.go('/home');
    } on ForceMfaException catch (e) {
      if (!mounted) return;
      context.read<AuthCubit>().setMfaFactor(e.factorId);
      context.go('/mfa-verify');
    } catch (e) {
      if (!mounted) return;
      showCustomSnackbar(context, _friendlyAuthError(e), isError: true);
    }
  }

  Future<void> _googleSignIn() async {
    try {
      final user = await context.read<AuthCubit>().signInWithGoogle(
        isSignUp: false,
      );
      if (!mounted) return;
      if (user == null) return; // user cancelled — no message needed

      context.read<AuthCubit>().setMfaFactor(null);
      showCustomSnackbar(context, 'Login successful!', isError: false);
      context.go('/home');
    } on ForceMfaException catch (e) {
      if (!mounted) return;
      context.read<AuthCubit>().setMfaFactor(e.factorId);
      context.go('/mfa-verify');
    } catch (e) {
      if (!mounted) return;
      showCustomSnackbar(context, _friendlyAuthError(e), isError: true);
    }
  }

  /// Converts raw exception messages into short, user-facing strings.
  static String _friendlyAuthError(Object e) {
    final raw = e.toString().toLowerCase();
    if (raw.contains('no vanguard account found') ||
        raw.contains('please sign up first') ||
        raw.contains('no account found')) {
      return 'No account found for this Google account. Please sign up first.';
    }
    if (raw.contains('deactivated')) {
      return 'This account has been deactivated. Please contact your administrator.';
    }
    if (raw.contains('invalid login') ||
        raw.contains('invalid credentials') ||
        raw.contains('wrong password') ||
        raw.contains('user not found')) {
      return 'Incorrect email or password. Please try again.';
    }
    if (raw.contains('email not confirmed')) {
      return 'Please confirm your email address before signing in.';
    }
    if (raw.contains('too many requests') || raw.contains('rate limit')) {
      return 'Too many attempts. Please wait a moment and try again.';
    }
    if (raw.contains('network') ||
        raw.contains('socket') ||
        raw.contains('connection')) {
      return 'No internet connection. Please check your network and try again.';
    }
    if (raw.contains('google sign-in')) {
      return e.toString().replaceFirst('Exception: ', '');
    }
    // Generic fallback — no raw details exposed
    return 'Something went wrong. Please try again.';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).colorScheme;
    final state = context.watch<AuthCubit>().state;
    final isLoading = state.isLoading;

    return Scaffold(
      body: Stack(
        children: [
          AnimatedBuilder(
            animation: _waveController,
            builder: (context, child) {
              return Positioned(
                top: -_waveFloat.value,
                left: 0,
                right: 0,
                child: SlideTransition(
                  position: _waveSlide,
                  child: FadeTransition(opacity: _waveOpacity, child: child!),
                ),
              );
            },
            child: SizedBox(
              height: 220,
              child: CustomPaint(
                painter: WavePainter(
                  theme.primary.withValues(alpha: 0.2),
                  true,
                ),
              ),
            ),
          ),

          AnimatedBuilder(
            animation: _bubbleFloat,
            builder: (context, child) {
              return Positioned(
                bottom: -80 + _bubbleFloat.value,
                right: -80,
                child: child!,
              );
            },
            child: Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: theme.secondary.withValues(alpha: 0.12),
              ),
            ),
          ),

          Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.all(25),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Image.asset(
                      'assets/logo/vanguard_512_logo.png',
                      fit: BoxFit.cover,
                      height: 150,
                    ),

                    Text(
                      "Vanguard",
                      style: TextStyle(
                        fontSize: 40,
                        fontWeight: FontWeight.bold,
                        fontFamily: GoogleFonts.dancingScript().fontFamily,
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Email
                    CustomInputField(
                      label: "Email",
                      controller: _emailController,
                      obscureText: false,
                      prefixIcon: Icons.email,
                      keyboardType: TextInputType.emailAddress,
                      fillColor: theme.surface.withValues(alpha: 0.1),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter your email';
                        }

                        if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,}$')
                            .hasMatch(value)) {
                          return 'Please enter a valid email';
                        }
                        return null;
                      },
                    ),

                    const SizedBox(height: 20),

                    // Password
                    CustomInputField(
                      label: "Password",
                      controller: _passwordController,
                      obscureText: _obscurePassword,
                      prefixIcon: Icons.lock,
                      fillColor: theme.surface.withValues(alpha: 0.1),
                      validator: (value) {
                        if (value == null || value.isEmpty) {
                          return 'Please enter your password';
                        }
                        return null;
                      },
                    ),

                    // const SizedBox(height: 5),

                    // Forgot Password
                    // Align(
                    //   alignment: Alignment.centerRight,
                    //   child: TextButton(
                    //     onPressed: () => context.go('/forgot-password'),
                    //     // () async {
                    //     //   final email = _emailController.text.trim();
                    //     //   if (email.isEmpty) {
                    //     //     showCustomSnackbar(
                    //     //       context,
                    //     //       "Please enter your email",
                    //     //       isError: true,
                    //     //     );
                    //     //     return;
                    //     //   }

                    //     //   // TODO: SETUP FORGOT PASSWORD FUNCTION
                    //     // },
                    //     child: Text(
                    //       "Forgot Password?",
                    //       style: TextStyle(color: theme.onSurface),
                    //     ),
                    //   ),
                    // ),
                    const SizedBox(height: 15),

                    // Sign In
                    PrimaryButton(
                      btnText: "Login",
                      onPressed: _login,
                      fontSize: 16,
                      padding: const EdgeInsets.symmetric(vertical: 12.0),
                      isLoading: isLoading,
                    ),
                    const SizedBox(height: 15),

                    // Divider
                    Row(
                      children: [
                        Expanded(child: Divider(color: Colors.grey[400])),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8.0),
                          child: Text(
                            "Or",
                            style: TextStyle(color: Colors.grey[600]),
                          ),
                        ),
                        Expanded(child: Divider(color: Colors.grey[400])),
                      ],
                    ),

                    const SizedBox(height: 15),

                    // Google Sign In
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        icon: Image.asset(
                          'assets/logo/google_logo.png',
                          width: 24,
                          height: 24,
                        ),
                        label: const Text(
                          'Google Sign In',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        onPressed: _googleSignIn,
                        style: OutlinedButton.styleFrom(
                          foregroundColor: theme.onSurface,
                          backgroundColor: theme.surface,
                          disabledBackgroundColor: theme.secondary.withValues(
                            alpha: 0.6,
                          ),
                          disabledForegroundColor: theme.onSecondary.withValues(
                            alpha: 0.5,
                          ),
                          padding: const EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: 12,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                            side: BorderSide(
                              color: theme.primary.withValues(alpha: 0.2),
                              width: 1,
                            ),
                          ),
                          elevation: 0,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Sign Up
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Text("Don't have an account yet? "),
                        GestureDetector(
                          onTap: navSignUp,
                          child: const Text(
                            "Sign up",
                            style: TextStyle(
                              color: Colors.blue,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
