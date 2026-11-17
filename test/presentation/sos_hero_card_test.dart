import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vanguard_mobile/presentation/widgets/home/sos_hero_card.dart';

void main() {
  late int sent;
  late int options;

  Future<void> hold(WidgetTester tester, int ms) async {
    for (var i = 0; i < ms ~/ 50; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pump(WidgetTester tester) async {
    sent = 0;
    options = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SosHeroCard(
            onActivate: () => sent++,
            onOptions: () => options++,
          ),
        ),
      ),
    );
  }

  testWidgets('holding until the ring is full sends the SOS once', (
    tester,
  ) async {
    await pump(tester);
    final g = await tester.startGesture(tester.getCenter(find.text('SOS')));
    await hold(tester, 500);
    expect(find.text('Keep holding to send SOS…'), findsOneWidget);
    expect(sent, 0);
    await hold(tester, 700);
    expect(sent, 1);
    await g.up();
    await tester.pump(const Duration(milliseconds: 300));
    expect(sent, 1);
    expect(options, 0);
  });

  testWidgets('letting go early sends nothing', (tester) async {
    await pump(tester);
    final g = await tester.startGesture(tester.getCenter(find.text('SOS')));
    await hold(tester, 600);
    await g.up();
    await hold(tester, 1000);
    expect(sent, 0);
    expect(options, 0);
  });

  testWidgets('a quick tap opens the options', (tester) async {
    await pump(tester);
    await tester.tap(find.text('SOS'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(options, 1);
    expect(sent, 0);
  });
}
