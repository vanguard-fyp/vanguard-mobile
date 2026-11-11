import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vanguard_mobile/data/model/incidents/assistance_request.dart';
import 'package:vanguard_mobile/presentation/views/user_home/request_help_page.dart';

final _now = DateTime.now();

final requests = [
  AssistanceRequest(
    id: 'a',
    displayId: 'SOS-2026-015',
    requestType: 'Other',
    status: 'Pending',
    description: 'Test for offline sensor IoT',
    location: 'Taman Teknologi Malaysia, Kuala Lumpur, Wilayah Persekutuan',
    peopleAffected: 3,
    createdAt: _now.subtract(const Duration(hours: 23)),
  ),
  AssistanceRequest(
    id: 'b',
    displayId: 'SOS-2026-016',
    requestType: 'Medical Assistance',
    status: 'Cancelled',
    description: 'Test for offline need help iot',
    location: 'Taman Teknologi Malaysia',
    peopleAffected: 12,
    mediaUrls: const ['x'],
    createdAt: _now.subtract(const Duration(hours: 23)),
  ),
  AssistanceRequest(
    id: 'c',
    displayId: 'SOS-2026-014',
    requestType: 'Rescue',
    status: 'Cancelled',
    description: 'SOS from the Vanguard app: this person pressed the emergency button and needs help now.',
    location: 'Taman Teknologi Malaysia',
    createdAt: _now.subtract(const Duration(days: 1)),
  ),
  AssistanceRequest(
    id: 'd',
    displayId: 'SOS-2026-013',
    requestType: 'Rescue',
    status: 'Resolved',
    description: 'SOS from the Vanguard app.',
    location: 'Taman Teknologi Malaysia',
    createdAt: _now.subtract(const Duration(days: 1)),
  ),
];

Future<void> _pump(
  WidgetTester tester, {
  void Function(AssistanceRequest)? onCancel,
}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: MyRequestsList(requests: requests, onCancel: onCancel ?? (_) {}),
      ),
    ),
  );
}

void main() {
  testWidgets('active and past are grouped; past rows are slim', (
    tester,
  ) async {
    await _pump(tester);
    expect(find.text('Active · 1'), findsOneWidget);
    expect(find.text('Past · 3'), findsOneWidget);
    // The live request shows its description; finished ones do not.
    expect(find.text('Test for offline sensor IoT'), findsOneWidget);
    expect(find.text('Test for offline need help iot'), findsNothing);
    // All four fit on one phone screen now.
    expect(find.text('SOS-2026-013 · 1 d ago'), findsOneWidget);
    expect(
      tester.getBottomLeft(find.text('SOS-2026-013 · 1 d ago')).dy,
      lessThan(844),
    );
  });

  testWidgets('cancel is offered only on the pending request', (tester) async {
    AssistanceRequest? cancelled;
    await _pump(tester, onCancel: (r) => cancelled = r);
    expect(find.text('Cancel SOS'), findsOneWidget);
    await tester.tap(find.text('Cancel SOS'));
    expect(cancelled?.id, 'a');
  });

  testWidgets('the detail sheet scrolls and offers cancel', (tester) async {
    AssistanceRequest? cancelled;
    await _pump(tester, onCancel: (r) => cancelled = r);
    await tester.tap(find.text('Test for offline sensor IoT'));
    await tester.pumpAndSettle();
    expect(find.text('What you told us'), findsOneWidget);
    await tester.tap(find.text('Help no longer needed? Cancel SOS'));
    await tester.pumpAndSettle();
    expect(cancelled?.id, 'a');
    expect(find.text('What you told us'), findsNothing); // sheet closed first
  });

  testWidgets('a past request opens without a cancel action', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('SOS-2026-014 · 1 d ago'));
    await tester.pumpAndSettle();
    expect(find.text('What you told us'), findsOneWidget);
    expect(find.text('Help no longer needed? Cancel SOS'), findsNothing);
  });
}
