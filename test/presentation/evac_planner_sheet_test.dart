import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vanguard_mobile/data/model/map/evacuation_route.dart';
import 'package:vanguard_mobile/presentation/views/map/map_page.dart';

/// The two places from the reported screenshot.
final sampleRoutes = [
  const EvacuationRoute(
    id: '1',
    name: 'Dewan Serbaguna Taman Maluri',
    destinationName: 'Dewan Serbaguna Taman Maluri',
    points: [],
    kind: 'Community hall',
    safetyLevel: 'Safe',
    distanceKm: 4.3,
    etaMinutes: 7,
    recommendation:
        "It's the closest safe hall, only 7 minutes away with no hazard zones on the route.",
    reasons: ['7 min drive', 'Community hall: check it is opened as a relief centre (PPS)'],
    safetyReasons: ['No active hazard zones on or near the route'],
    address: 'Jalan Wira 1, Kampung Pandan, 55100 Kuala Lumpur, Wilayah Persekutuan',
    source: 'Google',
  ),
  const EvacuationRoute(
    id: '2',
    name: 'Dewan Serbaguna Tasik Ampang Hilir',
    destinationName: 'Dewan Serbaguna Tasik Ampang Hilir',
    points: [],
    kind: 'Community hall',
    safetyLevel: 'Safe',
    distanceKm: 6.0,
    etaMinutes: 9,
    reasons: ['9 min drive', 'Community hall: check it is opened as a relief centre (PPS)'],
    safetyReasons: ['No active hazard zones on or near the route'],
    address: '1, Lorong 1, Kampung Desa Pahlawan, 55000 Ampang, Selangor',
    source: 'Google',
  ),
];

Widget sheetApp({void Function(EvacuationRoute)? onSelect}) => MaterialApp(
  home: Scaffold(
    body: Align(
      alignment: Alignment.bottomCenter,
      child: EvacRoutePlannerSheet(
        loadPlan: (_, _) async => sampleRoutes,
        onSelect: onSelect ?? (_) {},
        onNoRoute: () {},
      ),
    ),
  ),
);

void main() {
  testWidgets('place cards are short: one safety line, one caveat', (tester) async {
    tester.view.physicalSize = const Size(390 * 3, 844 * 3);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(sheetApp());
    await tester.pumpAndSettle();

    expect(find.text('Best'), findsOneWidget);
    expect(find.text('7 min'), findsOneWidget);
    expect(find.text('No active hazard zones on or near the route'), findsNWidgets(2));
    // Address only on the top pick.
    expect(find.textContaining('Jalan Wira 1'), findsOneWidget);
    expect(find.textContaining('Kampung Desa Pahlawan'), findsNothing);
    // The old intro sentence and separate source line are gone.
    expect(find.textContaining('Real places near you'), findsNothing);
    expect(find.textContaining('Places: Google'), findsOneWidget);
  });

  testWidgets('a ready tab shows results while slower tabs keep loading', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Align(
            alignment: Alignment.bottomCenter,
            child: EvacRoutePlannerSheet(
              loadPlan: (need, _) => need == 'shelter'
                  ? Future.value(sampleRoutes)
                  : Future.delayed(const Duration(seconds: 30), () => sampleRoutes),
              onSelect: (_) {},
              onNoRoute: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // Shelter is ready and shown immediately, not hidden behind the others.
    expect(find.text('Best'), findsOneWidget);

    // Switching to a still-loading tab shows live progress instead.
    await tester.tap(find.text('Medical help'));
    await tester.pump(const Duration(seconds: 5));
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    expect(find.textContaining('AI is analysing live conditions'), findsOneWidget);

    await tester.pump(const Duration(seconds: 30));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Best'), findsOneWidget);
  });

  testWidgets('tapping a card selects that place', (tester) async {
    EvacuationRoute? picked;
    await tester.pumpWidget(sheetApp(onSelect: (r) => picked = r));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Dewan Serbaguna Tasik Ampang Hilir'));
    expect(picked?.id, '2');
  });
}
