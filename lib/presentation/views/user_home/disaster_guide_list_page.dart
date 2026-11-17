import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import 'package:vanguard_mobile/data/static/hazard_guide_data.dart';
import 'package:vanguard_mobile/presentation/views/user_home/disaster_guide_detail_page.dart';
import 'package:vanguard_mobile/presentation/widgets/home/hazard_art.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// All hazard guides, as the same slanted-image cards used by the home
/// "Safety tips" carousel.
class DisasterGuideListPage extends StatelessWidget {
  const DisasterGuideListPage({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(Icons.chevron_left, color: palette.ink),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'Safety tips',
          style: TextStyle(
            color: palette.ink,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        itemCount: kHazardGuides.length + 1,
        separatorBuilder: (_, i) => SizedBox(height: i == 0 ? 14 : 12),
        itemBuilder: (context, i) {
          if (i == 0) {
            return Row(
              children: [
                Icon(
                  Icons.offline_bolt_rounded,
                  size: 16,
                  color: palette.discIcon,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Every guide works offline, no internet needed.',
                    style: TextStyle(fontSize: 13, color: palette.inkSoft),
                  ),
                ),
              ],
            );
          }
          final g = kHazardGuides[i - 1];
          return _GuideCard(
            entry: g,
            onTap: () {
              HapticFeedback.selectionClick();
              context.push(
                Uri(
                  path: '/guide-detail',
                  queryParameters: {
                    'type': g.label.toLowerCase().replaceAll(' ', '-'),
                  },
                ).toString(),
                extra: DisasterGuideArgs(
                  icon: g.icon,
                  label: g.label,
                  index: g.index,
                ),
              );
            },
          );
        },
      ),
    );
  }
}

class _GuideCard extends StatelessWidget {
  const _GuideCard({required this.entry, required this.onTap});

  final HazardGuide entry;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);

    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: SizedBox(
          height: 108,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                width: 112,
                child: ClipPath(
                  clipper: const SlantedRightClip(slant: 16),
                  child: HazardPhoto(guide: entry, iconSize: 28),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              entry.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                                color: palette.ink,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          SeverityPill(guide: entry),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        entry.subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: palette.inkSoft,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: palette.inkSoft,
                  size: 22,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
