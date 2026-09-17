import 'package:flutter/material.dart';
import 'app_semantic_colors.dart';

/// Returns the semantic [Color] for a given [severity] string.
///
/// Mapping:
/// - `'critical'` / `'red'`    → [ColorScheme.error]
/// - `'high'` / `'orange'`     → [AppSemanticColors.warning]
/// - `'medium'` / `'amber'`    → [AppSemanticColors.warning] at 70% opacity
/// - `'low'` / `'green'`       → [AppSemanticColors.success]
/// - anything else             → [AppSemanticColors.warning] (safe default)
Color severityColor(BuildContext ctx, String severity) {
  final cs  = Theme.of(ctx).colorScheme;
  final sem = AppSemanticColors.of(ctx);
  switch (severity.toLowerCase().trim()) {
    case 'critical':
    case 'red':
      return cs.error;
    case 'high':
    case 'orange':
      return sem.warning;
    case 'medium':
    case 'amber':
      return sem.warning.withValues(alpha: 0.70);
    case 'low':
    case 'green':
      return sem.success;
    default:
      return sem.warning;
  }
}

/// Returns the semantic [Color] for a GDACS [alertLevel] string.
///
/// Mapping:
/// - `'red'`    → [ColorScheme.error]
/// - `'orange'` → [AppSemanticColors.warning]
/// - `'green'`  → [AppSemanticColors.success]
/// - `null` / unknown → [AppSemanticColors.warning]
Color alertLevelColor(BuildContext ctx, String? alertLevel) {
  final cs  = Theme.of(ctx).colorScheme;
  final sem = AppSemanticColors.of(ctx);
  switch (alertLevel?.toLowerCase().trim()) {
    case 'red':
      return cs.error;
    case 'orange':
      return sem.warning;
    case 'green':
      return sem.success;
    default:
      return sem.warning;
  }
}
