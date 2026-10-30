import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:http/http.dart' as http;
import 'package:integration_test/integration_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/main.dart' as application;
import 'package:vanguard_mobile/domain/incidents/emergency_request_cubit.dart';
import 'package:vanguard_mobile/presentation/views/user_home/user_home_page.dart';
import 'package:vanguard_mobile/presentation/views/incidents/gdacs_detail_page.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'real login, private SOS history, officer update and owner cancellation',
    (tester) async {
      const base = String.fromEnvironment('API_BASE_URL');
      const email = String.fromEnvironment('TEST_CITIZEN_EMAIL');
      const password = String.fromEnvironment('TEST_CITIZEN_PASSWORD');
      expect(Uri.parse(base).host, anyOf('10.0.2.2', '127.0.0.1', 'localhost'));

      Future<void> visible(Finder finder) async {
        for (var i = 0; i < 300; i++) {
          await tester.pump(const Duration(milliseconds: 200));
          if (finder.evaluate().isNotEmpty) return;
        }
        debugPrint(
          'Visible screen text: ${find.byType(Text).evaluate().map((e) => (e.widget as Text).data ?? '').join(' | ')}',
        );
        final app = tester.widget<application.MyApp>(
          find.byType(application.MyApp),
        );
        debugPrint(
          'Auth state: signedIn=${app.authCubit.state.isAuthenticated}, loading=${app.authCubit.state.isLoading}, error=${app.authCubit.state.error}',
        );
        fail('Screen did not become ready: $finder');
      }

      application.main();
      await visible(find.text('Skip'));
      await tester.tap(find.text('Skip'));
      await visible(find.byType(TextFormField));
      await tester.enterText(
        find.byType(TextFormField).at(0),
        'invalid-address',
      );
      await tester.ensureVisible(find.text('Login'));
      await tester.tap(find.text('Login'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Please enter a valid email'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).at(0), email);
      await tester.enterText(find.byType(TextFormField).at(1), password);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.ensureVisible(find.text('Login'));
      await tester.tap(find.text('Login'));
      await visible(find.byType(HomeScreen));

      final router = GoRouter.of(tester.element(find.byType(HomeScreen)));
      router.go('/request-help');
      await visible(find.text('Send request'));
      final description =
          'Emulator integration SOS ${DateTime.now().millisecondsSinceEpoch}';
      final field = find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            (widget.decoration?.hintText ?? '').startsWith('Who needs help'),
      );
      await tester.enterText(field, description);
      // Fixture coordinates exercise the real form and service without depending on a physical GPS fix.
      tester
          .element(field)
          .read<EmergencyRequestCubit>()
          .setLocation(lat: 6.12, lng: 102.24, name: 'Integration location');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(const Duration(seconds: 5));
      await tester.ensureVisible(find.text('Send request'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Send request'));
      await visible(find.byType(RefreshIndicator));
      await visible(find.text(description));

      final token = Supabase.instance.client.auth.currentSession!.accessToken;
      final headers = {
        'Authorization': 'Bearer $token',
        'Content-Type': 'application/json',
      };
      final response = await http.get(
        Uri.parse('$base/incidents/assistance-requests'),
        headers: headers,
      );
      expect(response.statusCode, 200);
      final records = jsonDecode(response.body) as List;
      final own = records.cast<Map>().singleWhere(
        (row) => row['description'] == description,
      );
      expect(
        own['reporter_user_id'] ?? own['reported_by_user_id'],
        Supabase.instance.client.auth.currentUser!.id,
      );

      final guest = await http.post(
        Uri.parse('$base/incidents/assistance-requests'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'description': 'Guest record hidden from mobile',
          'location': 'Integration location',
          'coordinates': [6.12, 102.24],
          'reporter_contact': '+60100000001',
        }),
      );
      expect(guest.statusCode, 201);
      final guestId = (jsonDecode(guest.body) as Map)['id'];
      final again = await http.get(
        Uri.parse('$base/incidents/assistance-requests'),
        headers: headers,
      );
      expect(
        (jsonDecode(again.body) as List).any((row) => row['id'] == guestId),
        isFalse,
      );

      final officer = await http.post(
        Uri.parse('$base/auth/login'),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': const String.fromEnvironment('TEST_OFFICER_EMAIL'),
          'password': const String.fromEnvironment('TEST_OFFICER_PASSWORD'),
        }),
      );
      expect(officer.statusCode, 200);
      final officerToken = (jsonDecode(officer.body) as Map)['access_token'];
      final acknowledged = await http.patch(
        Uri.parse('$base/incidents/assistance-requests/${own['id']}/status'),
        headers: {
          'Authorization': 'Bearer $officerToken',
          'Content-Type': 'application/json',
        },
        body: jsonEncode({'status': 'Acknowledged'}),
      );
      expect(acknowledged.statusCode, 200);
      final refresh = find.byType(RefreshIndicator);
      await visible(refresh);
      tester.state<RefreshIndicatorState>(refresh).show();
      await visible(find.text('Acknowledged'));
      await tester.tap(find.text('Cancel SOS').first);
      await visible(find.text('Cancel this SOS?'));
      await tester.tap(find.text('Cancel SOS').last);
      await visible(find.text('Cancelled'));
      final closed = await http.get(
        Uri.parse('$base/incidents/assistance-requests'),
        headers: headers,
      );
      expect(
        (jsonDecode(closed.body) as List).cast<Map>().singleWhere(
          (row) => row['id'] == own['id'],
        )['status'],
        'Cancelled',
      );

      for (final path in [
        '/home',
        '/search',
        '/map',
        '/profile',
        '/guide',
        '/guide-detail?type=flood',
        '/voice-call',
      ]) {
        router.go(path);
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        expect(
          tester.takeException(),
          isNull,
          reason: 'Actual emulator route $path',
        );
      }
      await visible(find.text('Find a responder'));
      expect(find.text('Find a responder'), findsOneWidget);
      final feed = await http
          .get(Uri.parse('$base/incidents/global'))
          .timeout(const Duration(seconds: 30));
      if (feed.statusCode == 200 &&
          (jsonDecode(feed.body) as List).isNotEmpty) {
        final id = (jsonDecode(feed.body) as List).first['eventId'];
        router.go('/gdacs/${Uri.encodeComponent(id.toString())}');
        await visible(find.byType(GdacsDetailPage));
        router.go('/gdacs/not-in-the-current-feed');
        await visible(find.text('Open incidents'));
        debugPrint('GDACS_LIVE_RESTORE_OK: valid feed ID and stale route ID');
      } else {
        debugPrint(
          'GDACS_LIVE_RESTORE_BLOCKED: upstream feed unavailable or empty',
        );
      }
      for (final path in [
        '/edit-profile',
        '/change-password',
        '/emergency-contact',
        '/search-disaster',
        '/incidents-list',
        '/disaster-guide',
        '/safety-guide/Flood',
      ]) {
        router.go(path);
        await tester.pump();
        await tester.pump(const Duration(seconds: 2));
        expect(
          tester.takeException(),
          isNull,
          reason: 'Actual emulator route $path',
        );
      }

      debugPrint(
        'LOCAL_INTEGRATION_OK: actual login, SOS write/read, officer acknowledgement, owner cancellation, and primary routes',
      );
    },
    timeout: const Timeout(Duration(minutes: 8)),
  );
}
