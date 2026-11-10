import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vanguard_mobile/presentation/widgets/call/handover_notes_card.dart';

const _notes = {
  'location': 'Taman Sri Muda, Shah Alam',
  'hazard_type': 'Flood',
  'caller_said': ['Water is up to my knees', 'My grandmother cannot walk'],
  'ai_advised': 'Move to the upper floor and keep your phone charged.',
};

Future<void> _pump(WidgetTester tester, {bool expanded = true}) async {
  tester.view.physicalSize = const Size(390 * 3, 844 * 3);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: HandoverNotesCard(notes: _notes, initiallyExpanded: expanded),
      ),
    ),
  ));
}

void main() {
  testWidgets('card shows short notes: facts, latest quote, advice', (tester) async {
    await _pump(tester);
    expect(find.text('Flood'), findsOneWidget);
    expect(find.text('Taman Sri Muda, Shah Alam'), findsOneWidget);
    // Only the latest thing the caller said.
    expect(find.text('“My grandmother cannot walk”'), findsOneWidget);
    expect(find.text('“Water is up to my knees”'), findsNothing);
    expect(find.textContaining('Advised: Move to the upper floor'), findsOneWidget);
  });

  testWidgets('card stays short', (tester) async {
    await _pump(tester);
    expect(tester.getSize(find.byType(HandoverNotesCard)).height, lessThan(240));
  });

  testWidgets('View all opens every note in a sheet', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('View all'));
    await tester.pumpAndSettle();
    expect(find.text('“Water is up to my knees”'), findsOneWidget);
    expect(find.text('Notes from Vanguard AI'), findsOneWidget);
  });

  testWidgets('header folds the card to a one-line summary and back', (tester) async {
    await _pump(tester);
    await tester.tap(find.text('AI notes'));
    await tester.pumpAndSettle();
    expect(find.text('Flood · Taman Sri Muda, Shah Alam'), findsOneWidget);
    expect(find.text('View all'), findsNothing);

    await tester.tap(find.text('AI notes'));
    await tester.pumpAndSettle();
    expect(find.text('View all'), findsOneWidget);
  });

  testWidgets('missing fields are simply left out', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(body: HandoverNotesCard(notes: {'hazard_type': 'Landslide'})),
    ));
    expect(find.text('Landslide'), findsOneWidget);
    expect(find.textContaining('Advised'), findsNothing);
  });
}
