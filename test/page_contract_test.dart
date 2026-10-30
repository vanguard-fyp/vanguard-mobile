import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:vanguard_mobile/core/config/app_data_mode.dart';
import 'package:vanguard_mobile/core/router.dart';
import 'package:vanguard_mobile/core/theme/app_semantic_colors.dart';
import 'package:vanguard_mobile/data/static/safety_guide_data.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/presentation/views/safety_guide/safety_guide_page.dart';
import 'package:vanguard_mobile/data/model/incidents/gdacs_event.dart';
import 'package:vanguard_mobile/data/model/matching/voice_room.dart';
import 'package:vanguard_mobile/data/static/hazard_guide_data.dart';
import 'package:vanguard_mobile/presentation/views/navigation_unavailable_page.dart';
import 'package:vanguard_mobile/presentation/views/incidents/gdacs_restore_page.dart';
import 'package:vanguard_mobile/presentation/views/incidents/gdacs_detail_page.dart';
import 'package:vanguard_mobile/presentation/views/user_home/disaster_guide_detail_page.dart';

Iterable<String> routePaths(
  List<RouteBase> routes, [
  String parent = '',
]) sync* {
  for (final route in routes) {
    if (route is GoRoute) {
      final path = route.path.startsWith('/')
          ? route.path
          : '$parent/${route.path}';
      yield path;
      yield* routePaths(route.routes, path);
    } else if (route is ShellRoute) {
      yield* routePaths(route.routes, parent);
    }
  }
}

void main() {
  testWidgets(
    'navigation rejects malformed and stale extras while preserving valid guides and alerts',
    (tester) async {
      final auth = AuthCubit(AppDataMode.api);
      final router = createRouter(auth);
      addTearDown(router.dispose);
      addTearDown(auth.close);
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (value) {
              context = value;
              return const SizedBox();
            },
          ),
        ),
      );
      final guide = kHazardGuides.first;
      final alert = GdacsEvent(
        title: 'Test alert',
        description: 'Test',
        date: DateTime(2026),
        lat: 6.12,
        lon: 102.24,
        eventId: 'test-id',
      );
      final closedRoom = VoiceRoom(
        id: 'test-room',
        roomId: 'test-channel',
        requesterId: 'a',
        helperId: 'b',
        status: 'completed',
        createdAt: DateTime(2026),
      );
      final cases = [
        (
          path: '/voice-call',
          uri: '/voice-call',
          extra: Object(),
          expected: NavigationUnavailablePage,
        ),
        (
          path: '/voice-call',
          uri: '/voice-call',
          extra: closedRoom,
          expected: NavigationUnavailablePage,
        ),
        (
          path: '/guide-detail',
          uri: '/guide-detail',
          extra: {'index': 0},
          expected: NavigationUnavailablePage,
        ),
        (
          path: '/guide-detail',
          uri: '/guide-detail',
          extra: DisasterGuideArgs(
            icon: guide.icon,
            label: guide.label,
            index: 999,
          ),
          expected: NavigationUnavailablePage,
        ),
        (
          path: '/guide-detail',
          uri: '/guide-detail?type=missing-guide',
          extra: null,
          expected: NavigationUnavailablePage,
        ),
        (
          path: '/guide-detail',
          uri:
              '/guide-detail?type=${guide.label.toLowerCase().replaceAll(' ', '-')}',
          extra: null,
          expected: DisasterGuideDetailPage,
        ),
        (
          path: '/guide-detail',
          uri: '/guide-detail',
          extra: DisasterGuideArgs(
            icon: guide.icon,
            label: guide.label,
            index: guide.index,
          ),
          expected: DisasterGuideDetailPage,
        ),
        (
          path: '/gdacs/:id',
          uri: '/gdacs/test-id',
          extra: {'eventId': 'test-id'},
          expected: GdacsRestorePage,
        ),
        (
          path: '/gdacs/:id',
          uri: '/gdacs/test-id',
          extra: alert,
          expected: GdacsDetailPage,
        ),
        (
          path: '/gdacs/:id',
          uri: '/gdacs/other-id',
          extra: alert,
          expected: GdacsRestorePage,
        ),
      ];
      for (final sample in cases) {
        final route = router.configuration.routes
            .whereType<GoRoute>()
            .singleWhere((route) => route.path == sample.path);
        final state = GoRouterState(
          router.configuration,
          uri: Uri.parse(sample.uri),
          matchedLocation: sample.uri,
          fullPath: sample.path,
          pathParameters: {'id': sample.uri.split('/').last},
          extra: sample.extra,
          pageKey: ValueKey(sample.uri),
        );
        final page = route.pageBuilder!(context, state) as CustomTransitionPage;
        expect(
          page.child.runtimeType,
          sample.expected,
          reason: '${sample.uri} / ${sample.extra.runtimeType}',
        );
      }
    },
  );
  testWidgets('all mobile routes enforce their signed-out boundary', (
    tester,
  ) async {
    final auth = AuthCubit(AppDataMode.api);
    final router = createRouter(auth);
    addTearDown(router.dispose);
    addTearDown(auth.close);
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (value) {
            context = value;
            return const SizedBox();
          },
        ),
      ),
    );
    const public = {
      '/landing',
      '/onboarding',
      '/login',
      '/register',
      '/forgot-password',
      '/reset-password',
      '/mfa-verify',
    };
    final paths = routePaths(router.configuration.routes).toList();
    expect(paths.length, greaterThan(25));
    for (final path in paths) {
      final state = GoRouterState(
        router.configuration,
        uri: Uri.parse(
          path.replaceAll(':id', 'test-id').replaceAll(':type', 'Flood'),
        ),
        matchedLocation: path,
        fullPath: path,
        pathParameters: const {},
        pageKey: ValueKey(path),
      );
      expect(
        await router.configuration.topRedirect(context, state),
        public.contains(path) ? isNull : '/login',
        reason: 'Signed-out access to $path',
      );
    }
    expect(tester.takeException(), isNull);
  });

  for (final type in SafetyGuideData.allTypes) {
    testWidgets('$type guide renders all phases on a compact phone', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final content = SafetyGuideData.get(type)!;
      expect(content.phases.map((phase) => phase.label), [
        'Before',
        'During',
        'After',
      ]);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(extensions: const [AppSemanticColors.light]),
          home: SafetyGuidePage(disasterType: type),
        ),
      );
      for (final phase in content.phases) {
        await tester.tap(find.text(phase.label));
        await tester.pumpAndSettle();
        expect(phase.steps, isNotEmpty);
        expect(find.text(phase.steps.first), findsOneWidget);
        expect(
          tester.takeException(),
          isNull,
          reason: '$type / ${phase.label}',
        );
      }
    });
  }

  testWidgets('unknown guide has an honest offline fallback', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SafetyGuidePage(disasterType: 'Unsupported hazard'),
      ),
    );
    expect(find.text('Guide not available'), findsOneWidget);
    expect(find.textContaining('call 999'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final path in ['/voice-call', '/gdacs/:id', '/guide-detail']) {
    testWidgets('$path handles a restored link without navigation extras', (
      tester,
    ) async {
      final auth = AuthCubit(AppDataMode.api);
      final router = createRouter(auth);
      addTearDown(router.dispose);
      addTearDown(auth.close);
      late BuildContext context;
      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (value) {
              context = value;
              return const SizedBox();
            },
          ),
        ),
      );
      final route = router.configuration.routes
          .whereType<GoRoute>()
          .singleWhere((route) => route.path == path);
      final state = GoRouterState(
        router.configuration,
        uri: Uri.parse(path.replaceAll(':id', 'test-id')),
        matchedLocation: path,
        fullPath: path,
        pathParameters: const {'id': 'test-id'},
        pageKey: ValueKey(path),
      );
      expect(
        () => route.pageBuilder!(context, state),
        returnsNormally,
        reason: 'Missing navigation data should show a fallback instead of a cast exception.',
      );
    });
  }
}
