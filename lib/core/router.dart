import 'package:vanguard_mobile/presentation/views/navigation_unavailable_page.dart';
import 'package:vanguard_mobile/presentation/views/incidents/gdacs_restore_page.dart';
import 'package:vanguard_mobile/data/static/hazard_guide_data.dart';

import 'dart:async';

import 'package:vanguard_mobile/core/theme/palette_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:vanguard_mobile/data/model/incidents/gdacs_event.dart';
import 'package:vanguard_mobile/data/model/map/map_focus.dart';
import 'package:vanguard_mobile/data/model/matching/voice_room.dart';
import 'package:vanguard_mobile/data/service/matching/agora_service.dart';
import 'package:vanguard_mobile/domain/agora/agora_provider.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/presentation/views/auth/multi_step_register_page.dart';
import 'package:vanguard_mobile/presentation/views/onboarding/onboarding_page.dart';
import 'package:vanguard_mobile/presentation/views/auth/forgot_password_page.dart';
import 'package:vanguard_mobile/presentation/views/home_page.dart';
import 'package:vanguard_mobile/presentation/views/incidents/gdacs_detail_page.dart';
import 'package:vanguard_mobile/presentation/views/incidents/incident_detail_page.dart';
import 'package:vanguard_mobile/presentation/views/incidents/incident_list_page.dart';
import 'package:vanguard_mobile/presentation/views/incidents/incidents_page.dart';
import 'package:vanguard_mobile/presentation/views/landing_page.dart';
import 'package:vanguard_mobile/presentation/views/auth/login_page.dart';
import 'package:vanguard_mobile/presentation/views/map/map_page.dart';
import 'package:vanguard_mobile/presentation/views/auth/mfa_verify_page.dart';
import 'package:vanguard_mobile/presentation/views/auth/reset_password_page.dart';
import 'package:vanguard_mobile/presentation/views/safety_guide/safety_guide_page.dart';
import 'package:vanguard_mobile/presentation/views/user_home/disaster_guide_detail_page.dart';
import 'package:vanguard_mobile/presentation/views/user_home/disaster_guide_list_page.dart';
import 'package:vanguard_mobile/presentation/views/user_home/disaster_search.dart';
import 'package:vanguard_mobile/presentation/views/user_home/notifications_page.dart';
import 'package:vanguard_mobile/presentation/views/user_home/request_help_page.dart';
import 'package:vanguard_mobile/presentation/views/user_home/user_home_page.dart';
import 'package:vanguard_mobile/presentation/views/user_match_talk/emergency_contacts_page.dart';
import 'package:vanguard_mobile/presentation/views/user_match_talk/matching_page.dart';
import 'package:vanguard_mobile/presentation/views/user_match_talk/voice_ai_assistant_page.dart';
import 'package:vanguard_mobile/presentation/views/user_match_talk/voice_call_page.dart';
import 'package:vanguard_mobile/presentation/views/user_profile/edit_password_page.dart';
import 'package:vanguard_mobile/presentation/views/user_profile/edit_profile_page.dart';
import 'package:vanguard_mobile/presentation/views/user_profile/feedback_support_page.dart';
import 'package:vanguard_mobile/presentation/views/user_profile/two_factor_auth_page.dart';
import 'package:vanguard_mobile/presentation/views/user_profile/user_profile_page.dart';
import 'package:vanguard_mobile/presentation/widgets/contact/contact_list.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();
final _shellNavigatorKey = GlobalKey<NavigatorState>();

CustomTransitionPage<void> _fadeThrough(GoRouterState state, Widget child) {
  return CustomTransitionPage<void>(
    key: state.pageKey,
    child: child,
    transitionDuration: const Duration(milliseconds: 250),
    transitionsBuilder: (_, animation, _, child) =>
        FadeTransition(opacity: animation, child: child),
  );
}

GoRouter createRouter(AuthCubit authCubit) {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: '/landing',
    refreshListenable: _CubitRefreshNotifier(authCubit.stream),
    redirect: (context, state) {
      final auth = authCubit.state;
      final location = state.matchedLocation;
      final isAuthRoute = const {
        '/landing',
        '/onboarding',
        '/login',
        '/register',
        '/forgot-password',
      }.contains(location);
      if (auth.needsMfaFactorId != null && location != '/mfa-verify') {
        return '/mfa-verify';
      }
      if (location == '/reset-password' || location == '/mfa-verify') {
        return null;
      }

      // If user signed in with Google but hasn't completed their emergency & safety profile
      if (auth.isAuthenticated && auth.user?.status == 'new_google') {
        if (location != '/complete-profile' && location != '/register') {
          final name = Uri.encodeQueryComponent(auth.user?.displayName ?? '');
          return '/complete-profile?name=$name';
        }
        return null;
      }

      if (location == '/complete-profile') {
        return auth.isAuthenticated ? null : '/login';
      }

      if (!auth.isAuthenticated) return isAuthRoute ? null : '/login';
      return isAuthRoute ? '/home' : null;
    },
    routes: [
      GoRoute(path: '/landing', builder: (_, _) => const LandingPage()),
      GoRoute(path: '/onboarding', builder: (_, _) => const OnboardingPage()),
      GoRoute(path: '/login', builder: (_, _) => const LoginPage()),
      GoRoute(
        path: '/forgot-password',
        builder: (_, _) => ForgotPasswordPage(),
      ),
      GoRoute(path: '/reset-password', builder: (_, _) => ResetPasswordPage()),
      GoRoute(
        path: '/register',
        builder: (_, state) => MultiStepRegisterPage(
          prefilledName: state.uri.queryParameters['googleName'],
        ),
      ),
      GoRoute(
        path: '/complete-profile',
        builder: (_, state) => MultiStepRegisterPage(
          profileCompletionOnly: true,
          prefilledName: state.uri.queryParameters['name'],
        ),
      ),
      GoRoute(
        path: '/two-fa',
        builder: (_, _) => const PaletteTheme(child: TwoFactorPage()),
      ),
      GoRoute(path: '/matching', builder: (_, _) => MatchingPage()),
      GoRoute(
        path: '/emergency-contacts',
        builder: (_, _) => const EmergencyContactsPage(),
      ),
      GoRoute(
        path: '/voice-call',
        pageBuilder: (_, state) =>
            state.extra is! VoiceRoom || !(state.extra as VoiceRoom).isJoinable
            ? _fadeThrough(
                state,
                const NavigationUnavailablePage(
                  message: 'The call details are no longer available. Find a responder to start a new connection.',
                  returnPath: '/matching',
                  actionLabel: 'Find a responder',
                ),
              )
            : CustomTransitionPage(
                key: state.pageKey,
                child: BlocProvider(
                  // Fresh cubit + fresh AgoraService scoped to this route.
                  // This avoids the double-initialisation bug that occurs when
                  // the root-level singleton cubit is reused across navigations.
                  create: (_) => VoiceCallCubit(AgoraService()),
                  child: VoiceCallPage(room: state.extra as VoiceRoom),
                ),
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
        builder: (_, state) => AIVoiceAssistantPage(
          room: state.extra is VoiceRoom ? state.extra as VoiceRoom : null,
        ),
      ),
      GoRoute(
        path: '/ai-assist',
        builder: (_, state) => AIVoiceAssistantPage(
          room: state.extra is VoiceRoom ? state.extra as VoiceRoom : null,
        ),
      ),
      GoRoute(
        path: '/edit-profile',
        builder: (_, _) => PaletteTheme(child: EditProfilePage()),
      ),
      GoRoute(
        path: '/change-password',
        builder: (_, _) => PaletteTheme(child: EditPassword()),
      ),
      GoRoute(path: '/mfa-verify', builder: (_, _) => MfaVerifyPage()),
      GoRoute(
        path: '/emergency-contact',
        builder: (_, _) => const PaletteTheme(child: ContactList()),
      ),
      GoRoute(
        path: '/feedback-support',
        builder: (_, _) => const FeedbackSupportPage(),
      ),
      GoRoute(
        path: '/notifications',
        builder: (_, state) =>
            NotificationsPage(focusId: state.uri.queryParameters['focus']),
      ),
      GoRoute(
        path: '/search-disaster',
        builder: (_, state) => DisasterSearchPage(
          initialQuery: state.uri.queryParameters['query'] ?? '',
        ),
      ),
      GoRoute(
        path: '/request-help',
        pageBuilder: (_, state) => _fadeThrough(state, const RequestHelpPage()),
      ),
      GoRoute(
        path: '/incidents-list',
        pageBuilder: (_, state) {
          final args = state.extra is IncidentListArgs
              ? state.extra as IncidentListArgs
              : const IncidentListArgs();
          return _fadeThrough(
            state,
            IncidentListPage(
              scope: args.scope,
              initialSection: args.initialSection,
            ),
          );
        },
      ),
      GoRoute(
        path: '/incidents/:id',
        pageBuilder: (_, state) => _fadeThrough(
          state,
          IncidentDetailPage(incidentId: state.pathParameters['id']!),
        ),
      ),
      GoRoute(
        path: '/gdacs/:id',
        pageBuilder: (_, state) => _fadeThrough(
          state,
          state.extra is GdacsEvent &&
                  (state.extra as GdacsEvent).eventId ==
                      state.pathParameters['id']
              ? GdacsDetailPage(event: state.extra as GdacsEvent)
              : GdacsRestorePage(eventId: state.pathParameters['id'] ?? ''),
        ),
      ),
      GoRoute(
        path: '/safety-guide/:type',
        pageBuilder: (_, state) => _fadeThrough(
          state,
          SafetyGuidePage(
            disasterType: Uri.decodeComponent(state.pathParameters['type']!),
          ),
        ),
      ),
      GoRoute(
        path: '/disaster-guide',
        pageBuilder: (_, state) =>
            _fadeThrough(state, const DisasterGuideListPage()),
      ),
      // Disaster guide list + detail are top-level (outside the shell) so they
      // open full-screen without the bottom nav bar.
      GoRoute(
        path: '/guide',
        pageBuilder: (_, state) =>
            _fadeThrough(state, const DisasterGuideListPage()),
      ),
      GoRoute(
        path: '/guide-detail',
        pageBuilder: (_, state) {
          final type = state.uri.queryParameters['type'];
          final matches = kHazardGuides.where(
            (guide) => guide.label.toLowerCase().replaceAll(' ', '-') == type,
          );
          final supplied = state.extra;
          final args = type != null && matches.isNotEmpty
              ? DisasterGuideArgs(
                  icon: matches.first.icon,
                  label: matches.first.label,
                  index: matches.first.index,
                )
              : type == null &&
                    supplied is DisasterGuideArgs &&
                    supplied.index >= 0 &&
                    supplied.index < kHazardGuides.length
              ? supplied
              : null;
          if (args == null) {
            return _fadeThrough(
              state,
              const NavigationUnavailablePage(
                message:
                    'This guide link is incomplete or no longer available.',
                returnPath: '/guide',
                actionLabel: 'Open safety guides',
              ),
            );
          }
          return _fadeThrough(
            state,
            DisasterGuideDetailPage(
              icon: args.icon,
              label: args.label,
              index: args.index,
            ),
          );
        },
      ),
      ShellRoute(
        navigatorKey: _shellNavigatorKey,
        builder: (_, _, child) => HomePage(child: child),
        routes: [
          GoRoute(path: '/home', builder: (_, _) => HomeScreen()),
          GoRoute(path: '/search', builder: (_, _) => const IncidentsPage()),
          GoRoute(
            path: '/map',
            builder: (_, state) =>
                MapPage(focus: MapFocus.fromQuery(state.uri.queryParameters)),
          ),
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
