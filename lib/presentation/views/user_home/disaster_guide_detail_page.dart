import 'package:flutter/material.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';

/// A clean, index-based safety guide for a single disaster type.
///
/// Content is held in parallel lists keyed by [index] (0–5, matching the home
/// Safety Tips order). The page is organised into calm, consistent sections —
/// a header, a quick tip, Do / Don't checklists, essential supplies, the
/// nearest evacuation centre and emergency contacts — all styled from the
/// shared [HomePalette] so light and dark modes stay consistent. Red is used
/// only for the "Don't" list and to dial emergency numbers.
/// Arguments passed via go_router `extra` to open a disaster guide detail
/// inside the shell (so the bottom nav bar stays visible).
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

  static const _tips = [
    'Move to higher ground immediately and avoid all flooded areas and roads.',
    'Drop, cover, and hold on. Stay indoors until shaking stops completely.',
    'Evacuate immediately to higher ground. Follow all tsunami alerts and warnings.',
    'Stay low to avoid smoke inhalation. Exit the building quickly but safely.',
    'Follow local evacuation routes and stay away from all lava zones and ash fall areas.',
    'Secure all loose objects and avoid outdoor activities until winds subside.',
  ];

  static const _severity = [
    'Alert',
    'Danger',
    'Danger',
    'Alert',
    'Alert',
    'Alert',
  ];

  static const _dosList = [
    [
      'Move to higher ground',
      'Turn off utilities if safe',
      'Prepare emergency kit',
      'Monitor weather updates',
    ],
    [
      'Drop under sturdy furniture',
      'Stay away from windows',
      'Keep emergency supplies ready',
      'Identify safe spots in advance',
    ],
    [
      'Evacuate to high ground',
      'Follow evacuation routes',
      'Listen to emergency broadcasts',
      'Move inland immediately',
    ],
    [
      'Crawl low under smoke',
      'Test doors before opening',
      'Use stairs only',
      'Close doors behind you',
    ],
    [
      'Evacuate if instructed',
      'Wear protective masks',
      'Stay indoors during ashfall',
      'Follow official guidance',
    ],
    [
      'Stay indoors',
      'Close windows and doors',
      'Avoid windows',
      'Secure outdoor items',
    ],
  ];

  static const _dontsList = [
    [
      "Don't drive through water",
      "Don't touch electrical equipment",
      "Don't return home too early",
      "Don't ignore warnings",
    ],
    [
      "Don't use elevators",
      "Don't rush outside",
      "Don't stand near windows",
      "Don't light matches if gas smell",
    ],
    [
      "Don't wait for visible waves",
      "Don't return before all-clear",
      "Don't go to beach",
      "Don't ignore warning signs",
    ],
    [
      "Don't use elevators",
      "Don't open hot doors",
      "Don't go back inside",
      "Don't inhale smoke",
    ],
    [
      "Don't approach lava flows",
      "Don't ignore evacuation orders",
      "Don't breathe volcanic ash",
      "Don't drive through ashfall",
    ],
    [
      "Don't go outside",
      "Don't stand near windows",
      "Don't use umbrellas",
      "Don't park under trees",
    ],
  ];

  static const _supplies = [
    [
      'Water (3-day supply)',
      'Non-perishable food',
      'Waterproof bags',
      'Life jackets',
      'Battery radio',
    ],
    [
      'First aid kit',
      'Flashlight & batteries',
      'Whistle',
      'Sturdy shoes',
      'Water bottles',
    ],
    [
      'Emergency backpack',
      'Important documents',
      'Phone charger',
      'Whistle',
      'First aid kit',
    ],
    [
      'Fire extinguisher',
      'Escape ladder',
      'Smoke masks',
      'Flashlight',
      'Blanket',
    ],
    [
      'Dust masks/N95',
      'Goggles',
      'Emergency supplies',
      'Battery radio',
      'Sealed food/water',
    ],
    [
      'Flashlight',
      'Battery radio',
      'First aid kit',
      'Water supply',
      'Non-perishable food',
    ],
  ];

  static const _evacuationCenters = [
    'Community Hall A, Downtown',
    'School Gym B, Central District',
    'Sports Complex C, Seaside',
    'City Fire Station D, Main Street',
    'Town Hall E, North Side',
    'Community Center F, West End',
  ];

  static const _iconColors = <Color>[
    Color(0xFF0369A1), // Floods
    Color(0xFFB45309), // Earthquake
    Color(0xFF0891B2), // Tsunami
    Color(0xFFDC2626), // Fire
    Color(0xFFEA580C), // Volcano
    Color(0xFF4F46E5), // Strong Winds
  ];

  static const _bgColors = <Color>[
    Color(0xFFE0F2FE), // Floods
    Color(0xFFFEF3C7), // Earthquake
    Color(0xFFCFFAFE), // Tsunami
    Color(0xFFFEE2E2), // Fire
    Color(0xFFFFEDD5), // Volcano
    Color(0xFFE0E7FF), // Strong Winds
  ];

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final isDanger = _severity[index] == 'Danger';
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final iconColor = index >= 0 && index < _iconColors.length
        ? _iconColors[index]
        : palette.accent;
    final bgColor = index >= 0 && index < _bgColors.length
        ? (isDark ? iconColor.withValues(alpha: 0.18) : _bgColors[index])
        : palette.accentSoft;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        foregroundColor: palette.ink,
        title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
        leading: GestureDetector(
          child: Icon(Icons.chevron_left),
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
            severity: _severity[index],
            isDanger: isDanger,
            palette: palette,
          ),
          const SizedBox(height: 16),
          _QuickTip(text: _tips[index], palette: palette),
          const SizedBox(height: 24),
          _SectionTitle('What to do', palette.accent),
          const SizedBox(height: 12),
          ..._dosList[index].map(
            (item) => _CheckItem(text: item, isDo: true, palette: palette),
          ),
          const SizedBox(height: 24),
          _SectionTitle("What not to do", AppColors.urgencyRed),
          const SizedBox(height: 12),
          ..._dontsList[index].map(
            (item) => _CheckItem(text: item, isDo: false, palette: palette),
          ),
          const SizedBox(height: 24),
          _SectionTitle('Essential supplies', palette.accent),
          const SizedBox(height: 12),
          _SuppliesCard(supplies: _supplies[index], palette: palette),
          const SizedBox(height: 24),
          _SectionTitle('Nearest evacuation center', palette.accent),
          const SizedBox(height: 12),
          _EvacuationCard(center: _evacuationCenters[index], palette: palette),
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

// ─── Quick tip ─────────────────────────────────────────────────────────────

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

// ─── Supplies ─────────────────────────────────────────────────────────────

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

// ─── Evacuation centre ───────────────────────────────────────────────────────

class _EvacuationCard extends StatelessWidget {
  const _EvacuationCard({required this.center, required this.palette});

  final String center;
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
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: palette.accentSoft,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(Icons.location_on_rounded, color: palette.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              center,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: palette.ink,
              ),
            ),
          ),
          Icon(Icons.chevron_right_rounded, color: palette.inkSoft),
        ],
      ),
    );
  }
}
