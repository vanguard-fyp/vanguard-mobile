import 'package:flutter/material.dart';

import 'package:vanguard_mobile/core/theme/app_semantic_colors.dart';
import 'package:vanguard_mobile/data/model/map/map_poi.dart';

/// Bottom sheet showing the details of a map [MapPoi].
///
/// Displays name, category, status, capacity (Shelter only), contact and
/// address. Any unavailable field falls back to a placeholder label.
class PoiBottomSheet extends StatelessWidget {
  const PoiBottomSheet({super.key, required this.poi});

  final MapPoi poi;

  static const String _placeholder = 'Not available';

  /// Whether this POI represents a shelter (capacity is only shown for shelters).
  bool get _isShelter {
    final normalized = poi.category.toLowerCase().replaceAll(' ', '');
    return normalized == 'shelter';
  }

  IconData get _categoryIcon {
    final normalized = poi.category.toLowerCase().replaceAll(' ', '');
    switch (normalized) {
      case 'shelter':
        return Icons.home_rounded;
      case 'hospital':
        return Icons.local_hospital_rounded;
      case 'logisticshub':
        return Icons.local_shipping_rounded;
      case 'roadclosure':
        return Icons.do_not_disturb_on_rounded;
      default:
        return Icons.place_rounded;
    }
  }

  Color _categoryColor(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sem = AppSemanticColors.of(context);
    final normalized = poi.category.toLowerCase().replaceAll(' ', '');
    switch (normalized) {
      case 'shelter':
        return sem.success;
      case 'hospital':
        return cs.primary;
      case 'logisticshub':
        return sem.warning;
      case 'roadclosure':
        return cs.error;
      default:
        return cs.onSurfaceVariant;
    }
  }

  String get _capacityText {
    if (poi.capacityMax == null && poi.capacityCurrent == null) {
      return _placeholder;
    }
    final current = poi.capacityCurrent?.toString() ?? '—';
    final max = poi.capacityMax?.toString() ?? '—';
    return '$current / $max';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final accent = _categoryColor(context);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: cs.onSurfaceVariant.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(_categoryIcon, color: accent, size: 28),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        poi.name.isNotEmpty ? poi.name : _placeholder,
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        poi.category.isNotEmpty ? poi.category : _placeholder,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            _DetailRow(
              icon: Icons.info_outline_rounded,
              label: 'Status',
              value: poi.status.isNotEmpty ? poi.status : _placeholder,
            ),
            if (_isShelter) ...[
              const SizedBox(height: 12),
              _DetailRow(
                icon: Icons.people_alt_rounded,
                label: 'Capacity',
                value: _capacityText,
              ),
            ],
            const SizedBox(height: 12),
            _DetailRow(
              icon: Icons.phone_rounded,
              label: 'Contact',
              value: (poi.contact != null && poi.contact!.isNotEmpty)
                  ? poi.contact!
                  : _placeholder,
            ),
            const SizedBox(height: 12),
            _DetailRow(
              icon: Icons.location_on_rounded,
              label: 'Address',
              value: (poi.address != null && poi.address!.isNotEmpty)
                  ? poi.address!
                  : _placeholder,
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: cs.onSurfaceVariant),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(value, style: theme.textTheme.bodyLarge),
            ],
          ),
        ),
      ],
    );
  }
}
