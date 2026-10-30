import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:vanguard_mobile/data/static/hazard_guide_data.dart';
import 'package:vanguard_mobile/presentation/views/user_home/disaster_guide_detail_page.dart';
import 'package:vanguard_mobile/presentation/widgets/home/hazard_art.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// Auto-scrolling carousel of disaster safety tips driven by [kHazardGuides].
///
/// Previously maintained its own duplicated _tips list — now reads directly
/// from the single source of truth so any guide added to [kHazardGuides]
/// automatically appears here.
class SafetyTipsCarousel extends StatefulWidget {
  const SafetyTipsCarousel({super.key, this.pagePadding = 16});

  final double pagePadding;

  @override
  State<SafetyTipsCarousel> createState() => _SafetyTipsCarouselState();
}

class _SafetyTipsCarouselState extends State<SafetyTipsCarousel> {
  late final PageController _controller;
  int _page = 0;

  Timer? _autoScrollTimer;
  static const Duration _autoScrollInterval = Duration(seconds: 4);

  @override
  void initState() {
    super.initState();
    _controller = PageController();
    _startAutoScroll();
  }

  void _startAutoScroll() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = Timer.periodic(_autoScrollInterval, (_) {
      if (!mounted || !_controller.hasClients) return;
      final next = (_page + 1) % kHazardGuides.length;
      _controller.animateToPage(
        next,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    });
  }

  void _pauseThenResumeAutoScroll() {
    _autoScrollTimer?.cancel();
    _autoScrollTimer = Timer(const Duration(seconds: 6), _startAutoScroll);
  }

  @override
  void dispose() {
    _autoScrollTimer?.cancel();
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
          child: _SectionHeader(title: 'Safety tips', onViewAll: _openAll),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 112,
          child: NotificationListener<ScrollNotification>(
            onNotification: (notification) {
              if (notification is UserScrollNotification) {
                _pauseThenResumeAutoScroll();
              }
              return false;
            },
            child: PageView.builder(
              controller: _controller,
              itemCount: kHazardGuides.length,
              onPageChanged: (i) => setState(() => _page = i),
              itemBuilder: (context, i) {
                final guide = kHazardGuides[i];
                return Padding(
                  padding: EdgeInsets.symmetric(horizontal: widget.pagePadding),
                  child: _SafetyTipCard(
                    guide: guide,
                    onTap: () => _open(guide),
                  ),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 10),
        Center(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(kHazardGuides.length, (i) {
              final active = i == _page;
              return GestureDetector(
                onTap: () {
                  _pauseThenResumeAutoScroll();
                  _controller.animateToPage(
                    i,
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeInOut,
                  );
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 2.5),
                  width: active ? 16 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: active
                        ? palette.discIcon
                        : palette.discIcon.withValues(alpha: 0.22),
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

  void _open(HazardGuide guide) {
    HapticFeedback.selectionClick();
    context.push(
      Uri(path: '/guide-detail', queryParameters: {'type': guide.label.toLowerCase().replaceAll(' ', '-')}).toString(),
      extra: DisasterGuideArgs(
        icon: guide.icon,
        label: guide.label,
        index: guide.index,
      ),
    );
  }

  void _openAll() {
    HapticFeedback.selectionClick();
    context.push('/guide');
  }
}

// ─── Tip card ────────────────────────────────────────────────────────────────

class _SafetyTipCard extends StatelessWidget {
  const _SafetyTipCard({required this.guide, required this.onTap});

  final HazardGuide guide;
  final VoidCallback onTap;

  /// Bundled photo for this hazard (e.g. assets/images/hazards/flash_flood.jpg).
  String get _photo {
    final slug = guide.label.toLowerCase().replaceAll(' ', '_');
    return 'assets/images/hazards/$slug.jpg';
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // The image leans into the text with a slanted edge.
            SizedBox(
              width: 128,
              child: ClipPath(
                clipper: const SlantedRightClip(),
                child: Image.asset(
                  _photo,
                  fit: BoxFit.cover,
                  // No photo bundled yet: the hazard's navy artwork.
                  errorBuilder: (_, _, _) =>
                      HazardArt(hazard: guide.label, icon: guide.icon),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 12, 12, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      guide.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      guide.subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        height: 1.35,
                        color: palette.inkSoft,
                      ),
                    ),
                    const Spacer(),
                    Row(
                      children: [
                        Text(
                          'Learn more',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: palette.discIcon,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 15,
                          color: palette.discIcon,
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Section header ──────────────────────────────────────────────────────────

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
            fontSize: 16,
            fontWeight: FontWeight.w700,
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
              color: palette.discIcon,
            ),
          ),
        ),
      ],
    );
  }
}
