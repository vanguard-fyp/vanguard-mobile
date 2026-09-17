import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
    final navTheme = theme.bottomNavigationBarTheme;
    final isDark = theme.brightness == Brightness.dark;
    final bottomPadding = MediaQuery.paddingOf(context).bottom;

    final primaryColor = theme.colorScheme.primary;
    final inactiveColor =
        navTheme.unselectedItemColor ??
        (isDark ? const Color(0xFF8FA3BF) : const Color(0xFF64748B));
    final barBgColor =
        navTheme.backgroundColor ??
        (isDark ? const Color(0xFF10192B) : Colors.white);
    final activeBgColor = primaryColor.withValues(alpha: isDark ? 0.22 : 0.12);

    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        bottomPadding > 0 ? bottomPadding + 8 : 16,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(28),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            height: 70,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            decoration: BoxDecoration(
              color: barBgColor.withValues(alpha: isDark ? 0.94 : 0.96),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(
                color: isDark
                    ? Colors.white.withValues(alpha: 0.10)
                    : primaryColor.withValues(alpha: 0.16),
                width: 1.2,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: isDark ? 0.35 : 0.08),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceAround,
              children: List.generate(iconList.length, (index) {
                final isSelected = currentIndex == index;
                final label = index < _labels.length ? _labels[index] : '';

                return Expanded(
                  child: Semantics(
                    selected: isSelected,
                    button: true,
                    label: label,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () {
                        if (!isSelected) {
                          HapticFeedback.selectionClick();
                          onTap(index);
                        }
                      },
                      splashColor: primaryColor.withValues(alpha: 0.12),
                      highlightColor: Colors.transparent,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOut,
                        width: double.infinity,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        padding: const EdgeInsets.symmetric(
                          vertical: 6,
                          horizontal: 4,
                        ),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? activeBgColor
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              iconList[index],
                              size: 21,
                              color: isSelected ? primaryColor : inactiveColor,
                            ),
                            const SizedBox(height: 3),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                label,
                                maxLines: 1,
                                style: TextStyle(
                                  color: isSelected
                                      ? primaryColor
                                      : inactiveColor,
                                  fontSize: 10.5,
                                  fontWeight: isSelected
                                      ? FontWeight.w800
                                      : FontWeight.w600,
                                  letterSpacing: -0.1,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
