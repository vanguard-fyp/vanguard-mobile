import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';

class BottomNavBar extends StatelessWidget {
  final int currentIndex;
  final Function(int) onTap;
  final List<IconData> iconList;

  const BottomNavBar({
    super.key,
    required this.currentIndex,
    required this.onTap,
    required this.iconList,
  });

  static const _labels = ['Home', 'Incidents', 'Map', 'Profile'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bottomPadding = MediaQuery.paddingOf(context).bottom;

    final barColor = isDark ? const Color(0xFF243247) : Colors.white;
    // Selected tab: a navy pill (the brand's deepest tone) with a white
    // icon + label; the rest show their icon only.
    // Dark mode: the brighter brand blue, so the pill stands off the bar.
    final pillColor = isDark
        ? AppColors.primaryDeep
        : HomePalette.of(context).hero.first;
    final inactiveColor = isDark
        ? const Color(0xFFAEBED6)
        : AppColors.inkSoftLight;

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        bottomPadding > 0 ? bottomPadding + 8 : 16,
      ),
      child: Container(
        height: 64,
        padding: const EdgeInsets.all(5),
        decoration: BoxDecoration(
          color: barColor,
          borderRadius: BorderRadius.circular(32),
          boxShadow: [
            BoxShadow(
              color: AppColors.navy.withValues(alpha: isDark ? 0.4 : 0.08),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: List.generate(iconList.length, (index) {
            final isSelected = currentIndex == index;
            final label = index < _labels.length ? _labels[index] : '';
            return Expanded(
              flex: isSelected ? 5 : 3,
              child: Semantics(
                selected: isSelected,
                button: true,
                label: label,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () {
                    if (!isSelected) {
                      HapticFeedback.selectionClick();
                      onTap(index);
                    }
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    // Fills the bar's full inner height: a rounded pill.
                    height: double.infinity,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: BoxDecoration(
                      color: isSelected ? pillColor : Colors.transparent,
                      borderRadius: BorderRadius.circular(27),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          iconList[index],
                          size: 22,
                          color: isSelected ? Colors.white : inactiveColor,
                        ),
                        if (isSelected) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.fade,
                              softWrap: false,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }
}
