import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:vanguard_mobile/data/model/map/affected_area.dart';
import 'package:vanguard_mobile/presentation/widgets/map/disaster_sheet.dart';
import 'package:vanguard_mobile/core/utils/myr_time.dart';

/// Bottom sheet detailing a disaster-[AffectedArea] (hazard zone): artwork
/// header, people affected, zone size, last update, what we know and advice.
class AffectedAreaSheet extends StatelessWidget {
  const AffectedAreaSheet({super.key, required this.area});

  final AffectedArea area;

  String _updated(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 60) return '${d.inMinutes.clamp(1, 59)} min ago';
    if (d.inHours < 24) return '${d.inHours} h ago';
    return DateFormat('d MMM').format(t.myr);
  }

  @override
  Widget build(BuildContext context) {
    final radius = area.radiusMeters;
    return DisasterSheet(
      hazard: area.disasterType,
      title: area.name.isNotEmpty ? area.name : 'Hazard zone',
      severity: area.severity,
      tag: 'Hazard zone',
      description: area.description,
      facts: [
        (
          icon: Icons.people_alt_rounded,
          value: area.affectedPopulation == null
              ? 'Not reported'
              : NumberFormat.compact().format(area.affectedPopulation),
          label: area.populationState == 'disputed' ? 'People affected (disputed)' : 'People affected',
        ),
        if (radius != null)
          (
            icon: Icons.radar_rounded,
            value: radius >= 1000
                ? '${(radius / 1000).toStringAsFixed(1)} km'
                : '${radius.round()} m',
            label: 'Zone radius',
          ),
        if (area.updatedAt != null)
          (
            icon: Icons.update_rounded,
            value: _updated(area.updatedAt!),
            label: 'Updated',
          ),
      ],
      actionLabel: 'Got it',
      actionIcon: Icons.check_rounded,
      onAction: () => Navigator.of(context).pop(),
    );
  }
}
