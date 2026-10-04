import 'package:flutter/material.dart';

import 'package:vanguard_mobile/data/static/hazard_guide_data.dart';
import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';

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

/// Detail view for a single disaster guide.
///
/// All content (quick tip, dos, don'ts, supplies) is now driven entirely by
/// [HazardGuide] from [kHazardGuides] — no more parallel index arrays here.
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
    final isDanger = guide?.isDanger ?? false;
    final severityLabel = guide?.severityLabel ?? 'Alert';
    final iconColor = guide?.iconColor ?? palette.accent;
    final bgColor =
        guide?.resolveTileBg(Theme.of(context).brightness) ??
        palette.accentSoft;

    if (guide == null) {
      return Scaffold(
        appBar: AppBar(title: Text(label)),
        body: const Center(child: Text('Guide not available.')),
      );
    }

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: palette.ink,
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        leading: GestureDetector(
          child: const Icon(Icons.chevron_left),
          onTap: () => Navigator.pop(context),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          _HeaderCard(
            icon: icon,
            iconColor: iconColor,
            bgColor: bgColor,
            label: label,
            severity: severityLabel,
            isDanger: isDanger,
            palette: palette,
          ),
          const SizedBox(height: 16),
          _QuickTip(text: guide.quickTip, palette: palette),
          const SizedBox(height: 24),
          _SectionTitle('Should Do', palette.accent),
          const SizedBox(height: 12),
          ...guide.dosList.map(
            (item) => _CheckItem(text: item, isDo: true, palette: palette),
          ),
          const SizedBox(height: 24),
          _SectionTitle('Avoid', AppColors.urgencyRed),
          const SizedBox(height: 12),
          ...guide.dontsList.map(
            (item) => _CheckItem(text: item, isDo: false, palette: palette),
          ),
          const SizedBox(height: 24),
          _SectionTitle('Emergency Supplies', palette.accent),
          const SizedBox(height: 12),
          _SuppliesCard(supplies: guide.supplies, palette: palette),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}

// ─── Header ──────────────────────────────────────────────────────────────────

class _HeaderCard extends StatelessWidget {
  const _HeaderCard({
    required this.icon,
    required this.iconColor,
    required this.bgColor,
    required this.label,
    required this.severity,
    required this.isDanger,
    required this.palette,
  });

  final IconData icon;
  final Color iconColor;
  final Color bgColor;
  final String label;
  final String severity;
  final bool isDanger;
  final HomePalette palette;

  @override
  Widget build(BuildContext context) {
    final badgeColor = isDanger ? AppColors.urgencyRed : palette.accent;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Container(
            width: 64,
            height: 64,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Icon(icon, size: 34, color: iconColor),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: palette.ink,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: badgeColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    severity.toUpperCase(),
                    style: TextStyle(
                      color: badgeColor,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                    ),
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

// ─── Quick tip ───────────────────────────────────────────────────────────────

class _QuickTip extends StatelessWidget {
  const _QuickTip({required this.text, required this.palette});

  final String text;
  final HomePalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.accentSoft,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.lightbulb_outline_rounded,
            color: palette.accent,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 14, height: 1.4, color: palette.ink),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Section title ───────────────────────────────────────────────────────────

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.title, this.accent);

  final String title;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 4,
          height: 18,
          decoration: BoxDecoration(
            color: accent,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 10),
        Text(
          title,
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: HomePalette.of(context).ink,
          ),
        ),
      ],
    );
  }
}

// ─── Do / Don't checklist item ───────────────────────────────────────────────

class _CheckItem extends StatelessWidget {
  const _CheckItem({
    required this.text,
    required this.isDo,
    required this.palette,
  });

  final String text;
  final bool isDo;
  final HomePalette palette;

  @override
  Widget build(BuildContext context) {
    final accent = isDo ? palette.accent : AppColors.urgencyRed;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            isDo ? Icons.check_circle_rounded : Icons.cancel_rounded,
            size: 20,
            color: accent,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 14, height: 1.3, color: palette.ink),
            ),
          ),
        ],
      ),
    );
  }
}

// ─── Supplies ────────────────────────────────────────────────────────────────

class _SuppliesCard extends StatelessWidget {
  const _SuppliesCard({required this.supplies, required this.palette});

  final List<String> supplies;
  final HomePalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.border),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: supplies
            .map(
              (supply) => Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: palette.accentSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  supply,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: palette.ink,
                  ),
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}
