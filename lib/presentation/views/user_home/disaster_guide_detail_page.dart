import 'package:flutter/material.dart';

import 'package:vanguard_mobile/data/static/hazard_guide_data.dart';
import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/app_tints.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/home/hazard_art.dart';

class DisasterGuideArgs {
  const DisasterGuideArgs({
    required this.icon,
    required this.label,
    required this.index,
  });

  final IconData icon;
  final String label;
  final int index;
}

/// The hazard's bundled photo (`assets/images/hazards/<slug>.jpg`), falling
/// back to its navy [HazardArt] when no photo is bundled. Shared by the home
/// carousel look, the guide list and this page.
class HazardPhoto extends StatelessWidget {
  const HazardPhoto({
    super.key,
    required this.guide,
    this.iconSize = 32,
    this.iconAlignment = Alignment.center,
    this.iconPadding = EdgeInsets.zero,
  });

  final HazardGuide guide;
  final double iconSize;
  final AlignmentGeometry iconAlignment;
  final EdgeInsetsGeometry iconPadding;

  @override
  Widget build(BuildContext context) {
    final slug = guide.label.toLowerCase().replaceAll(' ', '_');
    return Image.asset(
      'assets/images/hazards/$slug.jpg',
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => HazardArt(
        hazard: guide.label,
        icon: guide.icon,
        iconSize: iconSize,
        iconAlignment: iconAlignment,
        iconPadding: iconPadding,
      ),
    );
  }
}

/// "Danger" (brick) or "Alert" (amber) pill, from the shared tint family.
class SeverityPill extends StatelessWidget {
  const SeverityPill({super.key, required this.guide, this.onImage = false});

  final HazardGuide guide;

  /// On artwork: solid surface background so it stays readable.
  final bool onImage;

  @override
  Widget build(BuildContext context) {
    final tint = guide.isDanger
        ? AppTint(
            AppColors.criticalBrick.withValues(alpha: 0.12),
            AppColors.criticalBrick,
          )
        : AppTint.of(context, AppTone.caution);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: onImage ? HomePalette.of(context).surface : tint.bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        guide.severityLabel,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: tint.ink,
        ),
      ),
    );
  }
}

/// Detail view for a single disaster guide: artwork hero, the one tip to
/// remember, what to do, what to avoid and the emergency kit.
class DisasterGuideDetailPage extends StatelessWidget {
  final IconData icon;
  final String label;
  final int index;

  const DisasterGuideDetailPage({
    super.key,
    required this.icon,
    required this.label,
    required this.index,
  });

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final guide = (index >= 0 && index < kHazardGuides.length)
        ? kHazardGuides[index]
        : null;

    final appBar = AppBar(
      backgroundColor: palette.background,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      leading: IconButton(
        tooltip: 'Back',
        icon: Icon(Icons.chevron_left, color: palette.ink),
        onPressed: () => Navigator.pop(context),
      ),
      title: Text(
        label,
        style: TextStyle(
          color: palette.ink,
          fontSize: 18,
          fontWeight: FontWeight.w700,
        ),
      ),
    );

    if (guide == null) {
      return Scaffold(
        backgroundColor: palette.background,
        appBar: appBar,
        body: Center(
          child: Text(
            'Guide not available.',
            style: TextStyle(color: palette.inkSoft),
          ),
        ),
      );
    }

    final aid = AppTint.of(context, AppTone.aid);
    const avoidInk = AppColors.criticalBrick;
    final avoidBg = AppColors.criticalBrick.withValues(alpha: 0.12);

    return Scaffold(
      backgroundColor: palette.background,
      appBar: appBar,
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          _Hero(guide: guide),
          const SizedBox(height: 14),
          _QuickTip(text: guide.quickTip),
          const SizedBox(height: 22),
          const _SectionLabel('What to do'),
          const SizedBox(height: 10),
          _ChecklistCard(
            items: guide.dosList,
            icon: Icons.check_rounded,
            ink: aid.ink,
            bg: aid.bg,
          ),
          const SizedBox(height: 22),
          const _SectionLabel('What to avoid'),
          const SizedBox(height: 10),
          _ChecklistCard(
            items: guide.dontsList,
            icon: Icons.close_rounded,
            ink: avoidInk,
            bg: avoidBg,
          ),
          const SizedBox(height: 22),
          const _SectionLabel('Emergency kit'),
          const SizedBox(height: 10),
          _SuppliesCard(supplies: guide.supplies),
        ],
      ),
    );
  }
}

// ─── Hero ────────────────────────────────────────────────────────────────────

class _Hero extends StatelessWidget {
  const _Hero({required this.guide});

  final HazardGuide guide;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        height: 190,
        child: Stack(
          fit: StackFit.expand,
          children: [
            HazardPhoto(
              guide: guide,
              iconSize: 48,
              iconAlignment: Alignment.topRight,
              iconPadding: const EdgeInsets.all(18),
            ),
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.4, 1],
                  colors: [
                    Colors.transparent,
                    AppColors.heroNavy.withValues(alpha: 0.85),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SeverityPill(guide: guide, onImage: true),
                  const Spacer(),
                  Text(
                    guide.label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    guide.subtitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.82),
                      fontSize: 13,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Quick tip ───────────────────────────────────────────────────────────────

class _QuickTip extends StatelessWidget {
  const _QuickTip({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: palette.disc,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.lightbulb_rounded,
              color: palette.discIcon,
              size: 20,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Remember this',
                  style: TextStyle(fontSize: 12.5, color: palette.inkSoft),
                ),
                const SizedBox(height: 3),
                Text(
                  text,
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.45,
                    fontWeight: FontWeight.w600,
                    color: palette.ink,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Section label ───────────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.title);

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: HomePalette.of(context).ink,
      ),
    );
  }
}

// ─── Do / avoid list ─────────────────────────────────────────────────────────

class _ChecklistCard extends StatelessWidget {
  const _ChecklistCard({
    required this.items,
    required this.icon,
    required this.ink,
    required this.bg,
  });

  final List<String> items;
  final IconData icon;
  final Color ink;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 54,
                endIndent: 16,
                color: palette.border,
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 16, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 26,
                    height: 26,
                    decoration: BoxDecoration(
                      color: bg,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, size: 16, color: ink),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(top: 3),
                      child: Text(
                        items[i],
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          color: palette.ink,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ─── Supplies ────────────────────────────────────────────────────────────────

class _SuppliesCard extends StatelessWidget {
  const _SuppliesCard({required this.supplies});

  final List<String> supplies;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final supply in supplies)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: palette.disc,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                supply,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: palette.discIcon,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
