import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vanguard_mobile/presentation/widgets/navigation/bottom_nav_bar.dart';

void main() {
  const icons = [Icons.home, Icons.warning, Icons.map, Icons.person];

  Future<List<int>> pumpBar(WidgetTester tester) async {
    final taps = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          bottomNavigationBar: BottomNavBar(
            currentIndex: 0,
            onTap: taps.add,
            iconList: icons,
          ),
        ),
      ),
    );
    return taps;
  }

  testWidgets('tapping another tab selects it', (tester) async {
    final taps = await pumpBar(tester);
    await tester.tap(find.byIcon(Icons.map));
    await tester.pumpAndSettle();
    expect(taps, [2]);
  });

  testWidgets('dragging the pill to another tab selects it', (tester) async {
    final taps = await pumpBar(tester);
    final from = tester.getCenter(find.byIcon(Icons.home));
    final to = tester.getCenter(find.byIcon(Icons.map));
    await tester.dragFrom(from, Offset(to.dx - from.dx, 0));
    await tester.pumpAndSettle();
    expect(taps, [2]);
  });

  testWidgets('holding the pill then sliding selects the tab under it', (
    tester,
  ) async {
    final taps = await pumpBar(tester);
    final from = tester.getCenter(find.byIcon(Icons.home));
    final to = tester.getCenter(find.byIcon(Icons.person));
    final gesture = await tester.startGesture(from);
    await tester.pump(const Duration(milliseconds: 700));
    await gesture.moveTo(Offset(to.dx, from.dy));
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();
    expect(taps, [3]);
  });

  testWidgets('a drag that starts off the pill does nothing', (tester) async {
    final taps = await pumpBar(tester);
    final from = tester.getCenter(find.byIcon(Icons.person));
    await tester.dragFrom(from, const Offset(-120, 0));
    await tester.pumpAndSettle();
    expect(taps, isEmpty);
  });
}
