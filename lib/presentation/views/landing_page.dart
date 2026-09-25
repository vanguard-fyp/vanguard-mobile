import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/presentation/views/onboarding/onboarding_page.dart';

class LandingPage extends StatefulWidget {
  const LandingPage({super.key});

  @override
  State<LandingPage> createState() => _LandingPageState();
}

class _LandingPageState extends State<LandingPage> {
  bool _isLoading = false;
  bool _showOnboarding = true;

  @override
  void initState() {
    super.initState();
    // _checkInitialNavigation();
  }

  Future<void> _checkInitialNavigation() async {
    final prefs = await SharedPreferences.getInstance();
    final hasSeenOnboarding = prefs.getBool('has_seen_onboarding') ?? false;

    if (!mounted) return;
    final isAuthenticated = context.read<AuthCubit>().state.isAuthenticated;

    if (isAuthenticated) {
      context.go('/home');
      return;
    }

    if (hasSeenOnboarding) {
      context.go('/login');
    } else {
      setState(() {
        _showOnboarding = true;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Color(0xFF0D1321),
        body: Center(
          child: CircularProgressIndicator(
            color: Color(0xFF648DE1),
          ),
        ),
      );
    }

    if (_showOnboarding) {
      return const OnboardingPage();
    }

    return const SizedBox.shrink();
  }
}