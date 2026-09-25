/// This is a [OLD REGISTER PAGE]

// import 'package:flutter/material.dart';
// import 'package:flutter_bloc/flutter_bloc.dart';
// import 'package:go_router/go_router.dart';
// import 'package:google_fonts/google_fonts.dart';
// import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
// import 'package:vanguard_mobile/presentation/views/legal/terms_privacy_page.dart';
// import 'package:vanguard_mobile/presentation/widgets/buttons/primary_button.dart';
// import 'package:vanguard_mobile/presentation/widgets/inputs/custom_input_field.dart';
// import 'package:vanguard_mobile/presentation/widgets/paint/wave_painter.dart';
// import 'package:vanguard_mobile/presentation/widgets/utils/snackbar_utility.dart';

// class RegisterPage extends StatefulWidget {
//   const RegisterPage({super.key});

//   @override
//   State<RegisterPage> createState() => _RegisterPageState();
// }

// class _RegisterPageState extends State<RegisterPage>
//     with TickerProviderStateMixin {
//   late AnimationController _waveController;
//   late AnimationController _bubbleController;

//   late Animation<double> _waveOpacity;
//   late Animation<Offset> _waveSlide;
//   late Animation<double> _waveFloat;

//   late Animation<double> _bubbleFloat;

//   final TextEditingController _emailController = TextEditingController();
//   final TextEditingController _passwordController = TextEditingController();
//   final TextEditingController _confirmPasswordController =
//       TextEditingController();
//   final _formKey = GlobalKey<FormState>();
//   final bool _obscurePassword = true;

//   void navLogin() {
//     context.go('/login');
//   }

//   @override
//   void initState() {
//     super.initState();

//     // Wave controller
//     _waveController = AnimationController(
//       vsync: this,
//       duration: const Duration(milliseconds: 900),
//     );

//     _waveOpacity = Tween<double>(
//       begin: 0,
//       end: 1,
//     ).animate(CurvedAnimation(parent: _waveController, curve: Curves.easeOut));

//     _waveSlide = Tween<Offset>(begin: const Offset(0, -0.2), end: Offset.zero)
//         .animate(
//           CurvedAnimation(parent: _waveController, curve: Curves.easeOutCubic),
//         );

//     _waveFloat = Tween<double>(begin: 0, end: 12).animate(
//       CurvedAnimation(parent: _waveController, curve: Curves.easeInOut),
//     );

//     _waveController.forward();

//     // Bubble controller
//     _bubbleController = AnimationController(
//       vsync: this,
//       duration: const Duration(seconds: 4),
//     )..repeat(reverse: true);

//     _bubbleFloat = Tween<double>(begin: 0, end: 20).animate(
//       CurvedAnimation(parent: _bubbleController, curve: Curves.easeInOut),
//     );
//   }

//   @override
//   void dispose() {
//     _waveController.dispose();
//     _bubbleController.dispose();
//     super.dispose();
//   }

//   Future<void> register() async {
//     if (!_formKey.currentState!.validate()) return;

//     final email = _emailController.text.trim();
//     final password = _passwordController.text.trim();

//     try {
//       await context.read<AuthCubit>().register(email, password);
//       if (mounted) {
//         showCustomSnackbar(context, 'Registration successful!', isError: false);
//         context.go('/login');
//       }
//     } catch (e) {
//       if (mounted) showCustomSnackbar(context, e.toString(), isError: true);
//     }
//   }

//   @override
//   Widget build(BuildContext context) {
//     final theme = Theme.of(context).colorScheme;
//     final state = context.watch<AuthCubit>().state;
//     final isLoading = state.isLoading;

//     return Scaffold(
//       body: Stack(
//         children: [
//           AnimatedBuilder(
//             animation: _waveController,
//             builder: (context, child) {
//               return Positioned(
//                 top: -_waveFloat.value,
//                 left: 0,
//                 right: 0,
//                 child: SlideTransition(
//                   position: _waveSlide,
//                   child: FadeTransition(opacity: _waveOpacity, child: child!),
//                 ),
//               );
//             },
//             child: Hero(
//               tag: 'waveHero',
//               child: SizedBox(
//                 height: 220,
//                 child: CustomPaint(
//                   painter: WavePainter(
//                     theme.secondary.withValues(alpha: 0.2),
//                     false,
//                   ),
//                 ),
//               ),
//             ),
//           ),

//           AnimatedBuilder(
//             animation: _bubbleFloat,
//             builder: (context, child) {
//               return Positioned(
//                 bottom: -100 + _bubbleFloat.value,
//                 left: -100,
//                 child: child!,
//               );
//             },
//             child: Container(
//               width: 200,
//               height: 200,
//               decoration: BoxDecoration(
//                 shape: BoxShape.circle,
//                 color: theme.secondary.withValues(alpha: 0.12),
//               ),
//             ),
//           ),

//           Center(
//             child: SingleChildScrollView(
//               padding: EdgeInsets.all(25),
//               child: Form(
//                 key: _formKey,
//                 child: Column(
//                   crossAxisAlignment: CrossAxisAlignment.center,
//                   children: [
//                     Image.asset(
//                       'assets/logo/vanguard_512_logo.png',
//                       fit: BoxFit.cover,
//                       height: 150,
//                     ),

//                     Text(
//                       "Create Account",
//                       style: TextStyle(
//                         fontSize: 40,
//                         fontWeight: FontWeight.bold,
//                         fontFamily: GoogleFonts.dancingScript().fontFamily,
//                       ),
//                     ),
//                     const SizedBox(height: 6),
//                     Text(
//                       "Join Vanguard and get started",
//                       style: TextStyle(color: theme.onSurfaceVariant),
//                     ),

//                     const SizedBox(height: 20),

//                     // Email
//                     CustomInputField(
//                       label: "Email",
//                       controller: _emailController,
//                       obscureText: false,
//                       prefixIcon: Icons.email,
//                       keyboardType: TextInputType.emailAddress,
//                       fillColor: theme.surface.withValues(alpha: 0.1),
//                       validator: (value) {
//                         if (value == null || value.isEmpty) {
//                           return 'Please enter your email';
//                         }

//                         if (!RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$')
//                             .hasMatch(value)) {
//                           return 'Please enter a valid email';
//                         }
//                         return null;
//                       },
//                     ),

//                     const SizedBox(height: 20),

//                     // Password
//                     CustomInputField(
//                       label: "Password",
//                       controller: _passwordController,
//                       obscureText: _obscurePassword,
//                       prefixIcon: Icons.lock,
//                       fillColor: theme.surface.withValues(alpha: 0.1),
//                       validator: (value) {
//                         if (value == null || value.isEmpty) {
//                           return 'Please enter your password';
//                         }
//                         if (value.length < 6) return 'Password too short';
//                         return null;
//                       },
//                       contentPadding: const EdgeInsets.symmetric(vertical: 12),
//                     ),

//                     const SizedBox(height: 20),

//                     CustomInputField(
//                       label: "Confirm Password",
//                       controller: _confirmPasswordController,
//                       obscureText: true,
//                       prefixIcon: Icons.lock_outline,
//                       fillColor: theme.surface.withValues(alpha: 0.1),
//                       validator: (value) {
//                         if (value == null || value.isEmpty) {
//                           return 'Please confirm your password';
//                         }
//                         if (value != _passwordController.text) {
//                           return 'Passwords do not match';
//                         }
//                         return null;
//                       },
//                     ),
//                     const SizedBox(height: 15),

//                     Wrap(
//                       alignment: WrapAlignment.center,
//                       children: [
//                         const Text(
//                           "By creating an account, you agree to our ",
//                           style: TextStyle(fontSize: 12),
//                         ),
//                         GestureDetector(
//                           onTap: () => Navigator.of(context).push(
//                             MaterialPageRoute(
//                               builder: (_) => const TermsPrivacyPage(),
//                             ),
//                           ),
//                           child: Text(
//                             "Terms & Privacy Policy",
//                             style: TextStyle(
//                               fontSize: 12,
//                               color: theme.primary,
//                               fontWeight: FontWeight.w600,
//                               decorationColor: theme.primary,
//                             ),
//                           ),
//                         ),
//                       ],
//                     ),

//                     const SizedBox(height: 20),

//                     // Create Account
//                     PrimaryButton(
//                       btnText: "Create Account",
//                       onPressed: register,
//                       fontSize: 16,
//                       padding: const EdgeInsets.symmetric(vertical: 12.0),
//                       isLoading: isLoading,
//                     ),

//                     const SizedBox(height: 15),

//                     // Login
//                     Row(
//                       mainAxisAlignment: MainAxisAlignment.center,
//                       children: [
//                         const Text("Already have an account? "),
//                         GestureDetector(
//                           onTap: navLogin,
//                           child: const Text(
//                             "Login",
//                             style: TextStyle(
//                               color: Colors.blue,
//                               fontWeight: FontWeight.bold,
//                             ),
//                           ),
//                         ),
//                       ],
//                     ),
//                   ],
//                 ),
//               ),
//             ),
//           ),
//         ],
//       ),
//     );
//   }
// }
