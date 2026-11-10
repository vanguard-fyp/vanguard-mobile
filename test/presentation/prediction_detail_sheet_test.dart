import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vanguard_mobile/data/model/incidents/hazard_prediction.dart';
import 'package:vanguard_mobile/presentation/widgets/incidents/prediction_strip.dart';

HazardPrediction _prediction(String advisory) => HazardPrediction(
  id: 'p1',
  hazardType: 'Flood',
  state: 'Kelantan',
  district: 'Kota Bharu',
  lat: 6.1,
  lng: 102.2,
  withinHours: 12,
  confidence: 80,
  advisory: advisory,
  distanceKm: 14,
);

Future<void> _pump(WidgetTester tester, String advisory) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: PredictionDetailSheet(prediction: _prediction(advisory), onViewMap: () {}),
    ),
  ));
}

void main() {
  testWidgets('long advisory is clamped with View more / View less', (tester) async {
    await _pump(tester, List.filled(40, 'Move valuables upstairs and prepare to evacuate.').join(' '));

    expect(find.text('Expected'), findsOneWidget);
    expect(find.text('~12 h'), findsOneWidget);
    expect(find.text('High'), findsOneWidget);
    expect(find.text('14 km'), findsOneWidget);
    expect(find.text('View more'), findsOneWidget);

    final collapsed = tester.getSize(find.byType(AnimatedSize)).height;
    await tester.tap(find.text('View more'));
    await tester.pumpAndSettle();
    expect(find.text('View less'), findsOneWidget);
    expect(tester.getSize(find.byType(AnimatedSize)).height, greaterThan(collapsed));
  });

  testWidgets('short advisory has no View more', (tester) async {
    await _pump(tester, 'Stay alert and follow official announcements.');
    expect(find.text('View more'), findsNothing);
    expect(find.text('View area on map'), findsOneWidget);
  });
}
