import 'package:animated_bottom_navigation_bar/animated_bottom_navigation_bar.dart';
import 'package:flutter/material.dart';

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

  @override
  Widget build(BuildContext context) {
    final navTheme = Theme.of(context).bottomNavigationBarTheme;

    return AnimatedBottomNavigationBar.builder(
      itemCount: iconList.length,
      activeIndex: currentIndex,
      onTap: onTap,

      gapLocation: GapLocation.center,
      notchSmoothness: NotchSmoothness.softEdge,
      elevation: 8,

      backgroundColor: navTheme.backgroundColor,
      splashColor: navTheme.selectedItemColor?.withValues(alpha: 0.2),

      tabBuilder: (index, isActive) {
        return AnimatedScale(
          scale: isActive ? 1.5 : 1.0,
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          child: Icon(
            iconList[index],
            size: 24,
            color: isActive
                ? navTheme.selectedItemColor
                : navTheme.unselectedItemColor,
          ),
        );
      },
    );
  }
}
