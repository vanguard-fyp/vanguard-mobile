import 'package:flutter/material.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';

/// The disaster-guide severity tier. Kept small and explicit so UIs can map it
/// to the right theme colour without stringly-typed comparisons.
enum HazardSeverity { alert, danger }

/// Shared visual + copy identity for a single disaster type, keyed by [index]
/// (0–5) which matches the home Safety Tips order.
///
/// All colours resolve from [AppColors] — the single source of truth — so the
/// guide list, guide detail and safety tips stay perfectly in sync and there
/// are no duplicated hex literals scattered across screens.
class HazardGuide {
  const HazardGuide({
    required this.index,
    required this.label,
    required this.subtitle,
    required this.icon,
    required this.iconColor,
    required this.bgColor,
    required this.severity,
  });

  final int index;
  final String label;
  final String subtitle;
  final IconData icon;
  final Color iconColor;
  final Color bgColor;
  final HazardSeverity severity;

  bool get isDanger => severity == HazardSeverity.danger;
  String get severityLabel => isDanger ? 'Danger' : 'Alert';

  /// Resolves the icon tile background for the current brightness. In dark mode
  /// the flat pastel tints read poorly, so a translucent icon tint is used.
  Color resolveTileBg(Brightness brightness) => brightness == Brightness.dark
      ? iconColor.withValues(alpha: 0.18)
      : bgColor;
}

/// The canonical, ordered list of hazard guides used across the home surface.
const List<HazardGuide> kHazardGuides = [
  HazardGuide(
    index: 0,
    label: 'Floods',
    subtitle: 'Move to high ground, avoid flooded roads.',
    icon: Icons.water_rounded,
    iconColor: AppColors.hazardFloodIcon,
    bgColor: AppColors.hazardFloodBg,
    severity: HazardSeverity.alert,
  ),
  HazardGuide(
    index: 1,
    label: 'Earthquake',
    subtitle: 'Drop, cover and hold on until shaking stops.',
    icon: Icons.public_rounded,
    iconColor: AppColors.hazardQuakeIcon,
    bgColor: AppColors.hazardQuakeBg,
    severity: HazardSeverity.danger,
  ),
  HazardGuide(
    index: 2,
    label: 'Tsunami',
    subtitle: 'Head inland immediately and stay on high ground.',
    icon: Icons.waves_rounded,
    iconColor: AppColors.hazardTsunamiIcon,
    bgColor: AppColors.hazardTsunamiBg,
    severity: HazardSeverity.danger,
  ),
  HazardGuide(
    index: 3,
    label: 'Fire',
    subtitle: 'Stay low under smoke and evacuate fast.',
    icon: Icons.local_fire_department_rounded,
    iconColor: AppColors.hazardFireIcon,
    bgColor: AppColors.hazardFireBg,
    severity: HazardSeverity.alert,
  ),
  HazardGuide(
    index: 4,
    label: 'Volcano',
    subtitle: 'Follow evacuation routes, avoid ashfall areas.',
    icon: Icons.terrain_rounded,
    iconColor: AppColors.hazardVolcanoIcon,
    bgColor: AppColors.hazardVolcanoBg,
    severity: HazardSeverity.alert,
  ),
  HazardGuide(
    index: 5,
    label: 'Strong Winds',
    subtitle: 'Stay indoors and secure all loose items.',
    icon: Icons.air_rounded,
    iconColor: AppColors.hazardWindIcon,
    bgColor: AppColors.hazardWindBg,
    severity: HazardSeverity.alert,
  ),
];
