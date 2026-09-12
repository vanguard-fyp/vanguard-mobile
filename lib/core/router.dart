import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:vanguard_mobile/data/model/voice_room.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/presentation/views/forgot_password_page.dart';
import 'package:vanguard_mobile/presentation/views/home_page.dart';
import 'package:vanguard_mobile/presentation/views/landing_page.dart';
import 'package:vanguard_mobile/presentation/views/login_page.dart';
import 'package:vanguard_mobile/presentation/views/map_page.dart';
import 'package:vanguard_mobile/presentation/views/mfa_verify_page.dart';
import 'package:vanguard_mobile/presentation/views/register_page.dart';
import 'package:vanguard_mobile/presentation/views/reset_password_page.dart';
import 'package:vanguard_mobile/presentation/views/sentiment_analysis_page.dart';
import 'package:vanguard_mobile/presentation/views/user_home/disaster_search.dart';
import 'package:vanguard_mobile/presentation/views/user_home/user_home_page.dart';
import 'package:vanguard_mobile/presentation/views/user_match_talk/matching_page.dart';
import 'package:vanguard_mobile/presentation/views/user_match_talk/voice_ai_assistant_page.dart';
import 'package:vanguard_mobile/presentation/views/user_match_talk/voice_call_page.dart';
import 'package:vanguard_mobile/presentation/views/user_profile/edit_password_page.dart';
import 'package:vanguard_mobile/presentation/views/user_profile/edit_profile_page.dart';
import 'package:vanguard_mobile/presentation/views/user_profile/two_factor_auth_page.dart';
import 'package:vanguard_mobile/presentation/views/user_profile/user_profile_page.dart';
import 'package:vanguard_mobile/presentation/widgets/contact/contact_list.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();
final _shellNavigatorKey = GlobalKey<NavigatorState>();

GoRouter createRouter(AuthCubit authCubit) {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/login',
    refreshListenable: _CubitRefreshNotifier(authCubit.stream),
    redirect: (context, state) {
      final auth = authCubit.state;
      final location = state.matchedLocation;
      final isAuthRoute = const {'/login', '/register', '/forgot-password'}
          .contains(location);
      if (auth.needsMfaFactorId != null && location != '/mfa-verify') {
        return '/mfa-verify';
      }
      if (location == '/reset-password' || location == '/mfa-verify') {
        return null;
      }
      if (!auth.isAuthenticated) return isAuthRoute ? null : '/login';
      return isAuthRoute ? '/home' : null;
    },
    routes: [
      GoRoute(path: '/landing', builder: (_, _) => const LandingPage()),
      GoRoute(path: '/login', builder: (_, _) => const LoginPage()),
      GoRoute(path: '/forgot-password', builder: (_, _) => ForgotPasswordPage()),
      GoRoute(path: '/reset-password', builder: (_, _) => ResetPasswordPage()),
      GoRoute(path: '/register', builder: (_, _) => const RegisterPage()),
      GoRoute(path: '/two-fa', builder: (_, _) => const TwoFactorPage()),
      GoRoute(path: '/matching', builder: (_, _) => MatchingPage()),
      GoRoute(
        path: '/voice-call',
        pageBuilder: (_, state) => CustomTransitionPage(
          key: state.pageKey,
          child: VoiceCallPage(room: state.extra as VoiceRoom),
          transitionDuration: const Duration(milliseconds: 600),
          transitionsBuilder: (_, animation, _, child) => FadeTransition(
            opacity: animation,
            child: ScaleTransition(
              scale: Tween(begin: 0.96, end: 1.0).animate(animation),
              child: child,
            ),
          ),
        ),
      ),
      GoRoute(
        path: '/ai-voice',
        builder: (_, state) => AIVoiceAssistantPage(room: state.extra as VoiceRoom),
      ),
      GoRoute(path: '/edit-profile', builder: (_, _) => EditProfilePage()),
      GoRoute(path: '/change-password', builder: (_, _) => EditPassword()),
      GoRoute(path: '/mfa-verify', builder: (_, _) => MfaVerifyPage()),
      GoRoute(path: '/emergency-contact', builder: (_, _) => ContactList()),
      GoRoute(
        path: '/search-disaster',
        builder: (_, state) => DisasterSearchPage(
          initialQuery: state.uri.queryParameters['query'] ?? '',
        ),
      ),
      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        builder: (_, _, child) => HomePage(child: child),
        routes: [
          GoRoute(path: '/home', builder: (_, _) => HomeScreen()),
          GoRoute(path: '/search', builder: (_, _) => const SentimentAnalysisPage()),
          GoRoute(path: '/map', builder: (_, _) => const MapPage()),
          GoRoute(path: '/profile', builder: (_, _) => UserProfileScreen()),
        ],
      ),
    ],
  );
}

class _CubitRefreshNotifier extends ChangeNotifier {
  _CubitRefreshNotifier(Stream<Object?> stream) {
    _subscription = stream.listen((_) => notifyListeners());
  }

  late final StreamSubscription<Object?> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
