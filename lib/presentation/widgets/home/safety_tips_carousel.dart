import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:vanguard_mobile/presentation/views/user_home/disaster_guide_detail_page.dart';
import 'package:vanguard_mobile/presentation/views/user_home/disaster_guide_list_page.dart';
import 'package:vanguard_mobile/presentation/widgets/home/home_palette.dart';

/// Horizontally-pageable safety tips card.
///
/// Each card links to the full [DisasterGuideDetailPage].
/// "View all" opens [DisasterGuideListPage] — the full offline guide library.
/// Emergency contacts have been removed; they live under the SOS sheet instead.
class SafetyTipsCarousel extends StatefulWidget {
  const SafetyTipsCarousel({super.key, this.pagePadding = 16});

  final double pagePadding;

  @override
  State<SafetyTipsCarousel> createState() => _SafetyTipsCarouselState();
}

class _SafetyTipsCarouselState extends State<SafetyTipsCarousel> {
  late final PageController _controller;
  int _page = 0;

  // Order and indices match DisasterGuideDetailPage's index-based content.
  static const _tips = <_SafetyTip>[
    _SafetyTip(
      index: 0,
      label: 'Floods',
      icon: Icons.water_rounded,
      line: 'Move to higher ground and avoid flooded roads.',
      iconColor: Color(0xFF0369A1),   // sky-700
      bgColor: Color(0xFFE0F2FE),     // sky-100
    ),
    _SafetyTip(
      index: 1,
      label: 'Earthquake',
      icon: Icons.public_rounded,
      line: 'Drop, cover and hold on until shaking stops.',
      iconColor: Color(0xFFB45309),   // amber-700
      bgColor: Color(0xFFFEF3C7),     // amber-100
    ),
    _SafetyTip(
      index: 2,
      label: 'Tsunami',
      icon: Icons.waves_rounded,
      line: 'Head inland and stay on high ground.',
      iconColor: Color(0xFF0891B2),   // cyan-600
      bgColor: Color(0xFFCFFAFE),     // cyan-100
    ),
    _SafetyTip(
      index: 3,
      label: 'Fire',
      icon: Icons.local_fire_department_rounded,
      line: 'Stay low under smoke and get out fast.',
      iconColor: Color(0xFFDC2626),   // red-600 (OK for fire/SOS icon)
      bgColor: Color(0xFFFEE2E2),     // red-100
    ),
    _SafetyTip(
      index: 4,
      label: 'Volcano',
      icon: Icons.terrain_rounded,
      line: 'Follow evacuation routes, avoid ashfall.',
      iconColor: Color(0xFFEA580C),   // orange-600
      bgColor: Color(0xFFFFEDD5),     // orange-100
    ),
    _SafetyTip(
      index: 5,
      label: 'Strong Winds',
      icon: Icons.air_rounded,
      line: 'Stay indoors and secure loose items.',
      iconColor: Color(0xFF4F46E5),   // indigo-600
      bgColor: Color(0xFFE0E7FF),     // indigo-100
    ),
  ];

  @override
  void initState() {
    super.initState();
    _controller = PageController();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.symmetric(horizontal: widget.pagePadding),
          child: _SectionHeader(
            title: 'Safety Tips',
            onViewAll: _openAll,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 108,
          child: PageView.builder(
            controller: _controller,
            itemCount: _tips.length,
            onPageChanged: (i) => setState(() => _page = i),
            itemBuilder: (context, index) {
              final tip = _tips[index];
              return Padding(
                padding: EdgeInsets.symmetric(horizontal: widget.pagePadding),
                child: _SafetyTipCard(tip: tip, onTap: () => _open(tip)),
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(_tips.length, (i) {
              final active = i == _page;
              return GestureDetector(
                onTap: () => _controller.animateToPage(
                  i,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeInOut,
                ),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: active ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: active
                        ? palette.accent
                        : palette.accent.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }

  void _open(_SafetyTip tip) {
    HapticFeedback.selectionClick();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => DisasterGuideDetailPage(
          icon: tip.icon,
          label: tip.label,
          index: tip.index,
        ),
      ),
    );
  }

  void _openAll() {
    HapticFeedback.selectionClick();
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const DisasterGuideListPage()),
    );
  }
}

class _SafetyTip {
  const _SafetyTip({
    required this.index,
    required this.label,
    required this.icon,
    required this.line,
    required this.iconColor,
    required this.bgColor,
  });

  final int index;
  final String label;
  final IconData icon;
  final String line;
  final Color iconColor;
  final Color bgColor;
}

class _SafetyTipCard extends StatelessWidget {
  const _SafetyTipCard({required this.tip, required this.onTap});

  final _SafetyTip tip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final resolvedBg =
        isDark ? tip.iconColor.withValues(alpha: 0.15) : tip.bgColor;

    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: palette.border),
          ),
          child: Row(
            children: [
              Container(
                width: 60,
                height: 60,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: resolvedBg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(tip.icon, color: tip.iconColor, size: 30),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      tip.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      tip.line,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.3,
                        color: palette.inkSoft,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Container(
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: tip.iconColor.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.arrow_forward_rounded,
                  color: tip.iconColor,
                  size: 17,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title, required this.onViewAll});

  final String title;
  final VoidCallback onViewAll;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: palette.ink,
          ),
        ),
        TextButton(
          onPressed: onViewAll,
          style: TextButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            minimumSize: Size.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          child: Text(
            'View all',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: palette.accent,
            ),
          ),
        ),
      ],
    );
  }
}
