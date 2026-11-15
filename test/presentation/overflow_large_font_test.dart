import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vanguard_mobile/presentation/views/incidents/incidents_page.dart';
import 'package:vanguard_mobile/presentation/widgets/sheets/hazard_type_tile.dart';

/// Regression: on a narrow phone (360 dp) with a larger system font, the
/// hazard tiles in "Report a hazard" overflowed, and the Trending chips under
/// the incidents search box overflowed when the keyboard was open.
void main() {
  const labels = [
    'Flood',
    'Flash Flood',
    'Landslide',
    'Storm',
    'Forest Fire',
    'Haze',
    'Earthquake',
    'Drought',
    'Other',
  ];

  for (final scale in [1.0, 1.15, 1.3, 1.6]) {
    testWidgets('hazard grid fits at font scale $scale on a 360 dp phone', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(360, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: const Size(360, 800),
              textScaler: TextScaler.linear(scale),
            ),
            child: Builder(
              builder: (context) => Scaffold(
                body: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: GridView(
                    shrinkWrap: true,
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      mainAxisSpacing: 10,
                      crossAxisSpacing: 10,
                      mainAxisExtent: HazardTypeTile.heightFor(
                        MediaQuery.textScalerOf(context),
                      ),
                    ),
                    children: [
                      for (final l in labels)
                        HazardTypeTile(
                          label: l,
                          icon: Icons.water_rounded,
                          selected: l == 'Flood',
                          onTap: () {},
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      // A RenderFlex overflow is reported as an exception in tests.
      expect(tester.takeException(), isNull);
      expect(find.text('Landslide'), findsOneWidget);
    });
  }

  group('trendingPanelMaxHeight', () {
    test('keyboard open on a small phone: fits what is left', () {
      // ~150 dp left under the header with the keyboard up.
      final h = trendingPanelMaxHeight(
        available: 150,
        textScale: 1.15,
        hasFilterChips: false,
      );
      expect(h, lessThanOrEqualTo(150 - (10 + 56 * 1.15 + 18)));
      expect(h, greaterThan(0));
    });

    test('plenty of room: at most half the space', () {
      expect(
        trendingPanelMaxHeight(
          available: 600,
          textScale: 1,
          hasFilterChips: true,
        ),
        300,
      );
    });

    test('no room at all: zero, never negative', () {
      expect(
        trendingPanelMaxHeight(
          available: 50,
          textScale: 1.3,
          hasFilterChips: true,
        ),
        0,
      );
    });
  });
}
