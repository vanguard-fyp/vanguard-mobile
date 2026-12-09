import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:vanguard_mobile/data/static/hazard_guide_data.dart';
import 'package:vanguard_mobile/data/static/hazard_guide_visuals.dart';
import 'package:vanguard_mobile/presentation/views/user_home/disaster_guide_detail_page.dart';

void main() {
  final flood = kHazardGuides[0];
  String short(String item) => visualFor(item).short;

  test('every guide item has a tile label and icon', () {
    final missing = [
      for (final g in kHazardGuides)
        for (final item in [...g.dosList, ...g.dontsList, ...g.supplies])
          if (!kGuideVisuals.containsKey(item)) '${g.label}: $item',
    ];
    expect(missing, isEmpty);
    for (final v in kGuideVisuals.values) {
      expect(v.short.split(' ').length, lessThanOrEqualTo(4), reason: v.short);
    }
  });

  Future<void> pumpGuide(WidgetTester tester) async {
    // Tall: the test font is wide, so text wraps far more than on a phone.
    tester.view.physicalSize = const Size(1080, 7200);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => DisasterGuideDetailPage(
                      icon: flood.icon,
                      label: flood.label,
                      index: flood.index,
                    ),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> scrollTo(WidgetTester tester, Finder f) => tester
      .scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).last);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('opens on What to do as short icon tiles, not sentences', (
    tester,
  ) async {
    await pumpGuide(tester);
    expect(find.text('Remember this'), findsOneWidget);
    expect(find.text('What to do'), findsOneWidget);
    expect(find.text('What to avoid'), findsOneWidget);
    expect(find.text('Emergency kit'), findsOneWidget);
    for (final item in flood.dosList) {
      expect(find.text(short(item)), findsOneWidget);
      expect(find.text(item), findsNothing);
    }
  });

  testWidgets('tapping a tile shows its full sentence', (tester) async {
    await pumpGuide(tester);
    final first = flood.dosList.first;
    await scrollTo(tester, find.text(short(first)));
    await tester.tap(find.text(short(first)));
    await tester.pumpAndSettle();
    expect(find.text(first), findsOneWidget);
    // Tapping again hides it.
    await tester.tap(find.text(short(first)));
    await tester.pumpAndSettle();
    expect(find.text(first), findsNothing);
  });

  testWidgets('switching tabs blooms the other section in', (tester) async {
    await pumpGuide(tester);
    await tester.tap(find.text('What to avoid'));
    await tester.pump(const Duration(milliseconds: 120));
    // Mid-bloom: the new tiles are already in place, growing in.
    expect(find.text(short(flood.dontsList.first)), findsOneWidget);
    await tester.pumpAndSettle();
    for (final item in flood.dontsList) {
      expect(find.text(short(item)), findsOneWidget);
    }
    expect(find.text(short(flood.dosList.first)), findsNothing);
  });

  testWidgets('tiles are centred: content in each tile, short last row', (
    tester,
  ) async {
    await pumpGuide(tester);
    await tester.tap(find.text('What to avoid'));
    await tester.pumpAndSettle();
    final labels = [for (final d in flood.dontsList) find.text(short(d))];
    // 5 items, 3 per row: the last row's 2 tiles sit evenly about the
    // middle column, not hugging the left.
    final middle = tester.getCenter(labels[1]).dx;
    final lastRow =
        (tester.getCenter(labels[3]).dx + tester.getCenter(labels[4]).dx) / 2;
    expect((lastRow - middle).abs(), lessThan(1));

    // In every tile the icon + label block is vertically centred.
    for (final label in labels) {
      final tile = find.ancestor(of: label, matching: find.byType(InkWell));
      final icon = find.descendant(of: tile, matching: find.byType(Icon));
      final box = tester.getRect(tile.first);
      final top = tester.getRect(icon.first).top - box.top;
      final bottom = box.bottom - tester.getRect(label).bottom;
      expect((top - bottom).abs(), lessThan(10), reason: short('$label'));
    }
  });

  testWidgets('kit tiles tick off, are remembered, and reset', (tester) async {
    await pumpGuide(tester);
    final total = flood.supplies.length;
    await tester.tap(find.text('Emergency kit'));
    await tester.pumpAndSettle();
    expect(find.text('0 of $total packed'), findsOneWidget);

    for (final item in flood.supplies.take(2)) {
      await scrollTo(tester, find.text(short(item)));
      await tester.tap(find.text(short(item)));
      await tester.pumpAndSettle();
    }
    expect(find.text('2 of $total packed'), findsOneWidget);
    expect(find.text('2/$total packed'), findsOneWidget);

    // Hold shows the full item instead of ticking it.
    final third = flood.supplies[3]; // label differs from its sentence
    await scrollTo(tester, find.text(short(third)));
    await tester.longPress(find.text(short(third)));
    await tester.pumpAndSettle();
    expect(find.text(third), findsOneWidget);
    expect(find.text('2 of $total packed'), findsOneWidget);

    // Leave and come back: the ticks are still there.
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('2/$total packed'), findsOneWidget);

    await tester.tap(find.text('Emergency kit'));
    await tester.pumpAndSettle();
    await scrollTo(tester, find.text('Reset'));
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(find.text('0 of $total packed'), findsOneWidget);
  });
}
