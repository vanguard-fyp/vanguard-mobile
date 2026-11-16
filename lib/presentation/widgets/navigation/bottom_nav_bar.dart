import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// Floating bottom bar. The selected tab is a navy pill with its label; tap a
/// tab to switch, or hold the pill (or just drag it sideways) and slide it to
/// another tab.
class BottomNavBar extends StatefulWidget {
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

  /// Width shares: an unselected tab takes [_rest], the selected one [_wide].
  static const double _rest = 3;
  static const double _wide = 5;

  @override
  State<BottomNavBar> createState() => _BottomNavBarState();
}

class _BottomNavBarState extends State<BottomNavBar>
    with SingleTickerProviderStateMixin {
  /// Where the pill is, in tabs: 0 is the first tab, 1.5 halfway between the
  /// second and third.
  late double _pos = widget.currentIndex.toDouble();
  late final AnimationController _slide = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 240),
  );
  double _from = 0;
  double _to = 0;

  bool _dragging = false;
  double _grab = 0;
  int _nearest = 0;

  int get _count => widget.iconList.length;

  @override
  void initState() {
    super.initState();
    _slide.addListener(() {
      final t = Curves.easeOutCubic.transform(_slide.value);
      setState(() => _pos = _from + (_to - _from) * t);
    });
  }

  @override
  void didUpdateWidget(BottomNavBar old) {
    super.didUpdateWidget(old);
    if (!_dragging && widget.currentIndex != old.currentIndex) {
      _slideTo(widget.currentIndex.toDouble());
    }
  }

  @override
  void dispose() {
    _slide.dispose();
    super.dispose();
  }

  void _slideTo(double target) {
    _from = _pos;
    _to = target;
    _slide.forward(from: 0);
  }

  /// How selected tab [i] is right now: 1 under the pill, 0 away from it.
  double _amount(int i) => (1 - (_pos - i).abs()).clamp(0.0, 1.0);

  double _unit(double width) =>
      width / (BottomNavBar._rest * (_count - 1) + BottomNavBar._wide);

  /// Which tab is under [x], given the tabs' current widths.
  int _tabAt(double x, double width) {
    final unit = _unit(width);
    var left = 0.0;
    for (var i = 0; i < _count; i++) {
      left +=
          (BottomNavBar._rest +
              (BottomNavBar._wide - BottomNavBar._rest) * _amount(i)) *
          unit;
      if (x < left) return i;
    }
    return _count - 1;
  }

  bool _startDrag(double x, double width) {
    final left = BottomNavBar._rest * _pos * _unit(width);
    if (x < left || x > left + BottomNavBar._wide * _unit(width)) return false;
    _slide.stop();
    _dragging = true;
    _grab = x - left;
    _nearest = _pos.round();
    return true;
  }

  void _dragTo(double x, double width) {
    if (!_dragging) return;
    final pos = ((x - _grab) / (BottomNavBar._rest * _unit(width))).clamp(
      0.0,
      (_count - 1).toDouble(),
    );
    final nearest = pos.round();
    if (nearest != _nearest) {
      _nearest = nearest;
      HapticFeedback.selectionClick();
    }
    setState(() => _pos = pos);
  }

  void _endDrag() {
    if (!_dragging) return;
    _dragging = false;
    final target = _pos.round();
    _slideTo(target.toDouble());
    if (target != widget.currentIndex) widget.onTap(target);
  }

  void _select(int index) {
    if (index == widget.currentIndex) return;
    HapticFeedback.selectionClick();
    widget.onTap(index);
  }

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
        child: LayoutBuilder(
          builder: (context, box) {
            final width = box.maxWidth;
            final unit = _unit(width);
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _select(_tabAt(d.localPosition.dx, width)),
              onLongPressStart: (d) {
                if (_startDrag(d.localPosition.dx, width)) {
                  HapticFeedback.mediumImpact();
                }
              },
              onLongPressMoveUpdate: (d) => _dragTo(d.localPosition.dx, width),
              onLongPressEnd: (_) => _endDrag(),
              onLongPressCancel: _endDrag,
              onHorizontalDragStart: (d) =>
                  _startDrag(d.localPosition.dx, width),
              onHorizontalDragUpdate: (d) => _dragTo(d.localPosition.dx, width),
              onHorizontalDragEnd: (_) => _endDrag(),
              onHorizontalDragCancel: _endDrag,
              child: Stack(
                children: [
                  // The pill slides under the icons.
                  Positioned(
                    left: BottomNavBar._rest * _pos * unit + 1,
                    top: 0,
                    bottom: 0,
                    width: BottomNavBar._wide * unit - 2,
                    child: AnimatedScale(
                      scale: _dragging ? 1.04 : 1,
                      duration: const Duration(milliseconds: 150),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: pillColor,
                          borderRadius: BorderRadius.circular(27),
                        ),
                      ),
                    ),
                  ),
                  Row(
                    children: List.generate(_count, (index) {
                      final amount = _amount(index);
                      final label = index < BottomNavBar._labels.length
                          ? BottomNavBar._labels[index]
                          : '';
                      return SizedBox(
                        width:
                            (BottomNavBar._rest +
                                (BottomNavBar._wide - BottomNavBar._rest) *
                                    amount) *
                            unit,
                        child: Semantics(
                          selected: index == widget.currentIndex,
                          button: true,
                          label: label,
                          onTap: () => _select(index),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                widget.iconList[index],
                                size: 22,
                                color: Color.lerp(
                                  inactiveColor,
                                  Colors.white,
                                  amount,
                                ),
                              ),
                              if (amount > 0)
                                Flexible(
                                  child: ClipRect(
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      widthFactor: amount,
                                      child: Opacity(
                                        opacity: amount,
                                        child: Padding(
                                          padding: const EdgeInsets.only(
                                            left: 6,
                                          ),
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
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}
