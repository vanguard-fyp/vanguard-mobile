import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vanguard_mobile/core/theme/app_semantic_colors.dart';
import 'package:vanguard_mobile/domain/map/map_data_cubit.dart';

/// A scrollable bottom sheet allowing the citizen to toggle the visibility of
/// each map layer. Reflects and mutates [MapDataCubit.state.visibleLayers].
class LayerTogglePanel extends StatelessWidget {
  const LayerTogglePanel({super.key});

  // ── Disaster response & live hazard layers ────────────────────────────────
  static const List<_LayerEntry> _hazardLayers = [
    _LayerEntry('incidents', 'Active Incidents', Icons.warning_amber_rounded),
    _LayerEntry(
      'affectedAreas',
      'Hazard / Warning Zones',
      Icons.crisis_alert_rounded,
    ),
    _LayerEntry('evacRoutes', 'Evacuation Routes', Icons.route_rounded),
  ];

  // ── Public emergency facilities (Live OpenStreetMap / Overpass) ───────────
  static const List<_LayerEntry> _facilityLayers = [
    _LayerEntry(
      'OsmShelter',
      'Evacuation Shelters & Relief Centres',
      Icons.night_shelter_rounded,
    ),
    _LayerEntry(
      'OsmHospital',
      'Hospitals & Medical Centres',
      Icons.local_hospital_rounded,
    ),
    _LayerEntry(
      'OsmClinic',
      'Clinics & Health Posts',
      Icons.medical_services_rounded,
    ),
    _LayerEntry('OsmPharmacy', 'Pharmacies', Icons.local_pharmacy_rounded),
    _LayerEntry(
      'OsmFireStation',
      'Fire & Rescue Stations',
      Icons.local_fire_department_rounded,
    ),
    _LayerEntry('OsmPolice', 'Police Stations', Icons.local_police_rounded),
  ];

  Color _colorFor(BuildContext context, String key) {
    final cs = Theme.of(context).colorScheme;
    final sem = AppSemanticColors.of(context);
    switch (key) {
      case 'incidents':
        return cs.error;
      case 'affectedAreas':
        return sem.warning;
      case 'evacRoutes':
        return cs.primary;
      case 'OsmShelter':
        return sem.success;
      case 'OsmHospital':
        return Colors.red.shade700;
      case 'OsmClinic':
        return cs.primary;
      case 'OsmPharmacy':
        return Colors.teal.shade700;
      case 'OsmFireStation':
        return Colors.deepOrange.shade800;
      case 'OsmPolice':
        return Colors.indigo.shade700;
      default:
        return cs.onSurfaceVariant;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final cubit = context.read<MapDataCubit>();

    return BlocBuilder<MapDataCubit, MapDataState>(
      builder: (context, state) {
        return ConstrainedBox(
          // Sized to its content (short entries stay short), capped at 85%.
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.85,
          ),
          child: SafeArea(
            top: false,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Drag handle
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(top: 12, bottom: 12),
                    decoration: BoxDecoration(
                      color: cs.onSurfaceVariant.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                // Header
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Row(
                    children: [
                      Icon(Icons.layers_rounded, color: cs.primary),
                      const SizedBox(width: 12),
                      Text(
                        'Map Layers & Filters',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                // Scrollable layer list
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
                    children: [
                      // ── Hazards & Routes ──────────────────────────────
                      _SectionHeader(
                        label: 'Disaster Hazards & Routes',
                        cs: cs,
                        theme: theme,
                      ),
                      for (final layer in _hazardLayers)
                        _LayerTile(
                          layer: layer,
                          color: _colorFor(context, layer.key),
                          isOn: state.visibleLayers.contains(layer.key),
                          onToggle: () => cubit.toggleLayer(layer.key),
                          cs: cs,
                        ),
                      const SizedBox(height: 12),
                      // ── Live OSM Public Facilities ─────────────────────
                      _SectionHeader(
                        label: 'Emergency Facilities',
                        cs: cs,
                        theme: theme,
                        subtitle: 'Live OpenStreetMap (Overpass API)',
                      ),
                      for (final layer in _facilityLayers)
                        _LayerTile(
                          layer: layer,
                          color: _colorFor(context, layer.key),
                          isOn: state.visibleLayers.contains(layer.key),
                          onToggle: () => cubit.toggleLayer(layer.key),
                          cs: cs,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.label,
    required this.cs,
    required this.theme,
    this.subtitle,
  });

  final String label;
  final ColorScheme cs;
  final ThemeData theme;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label.toUpperCase(),
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.8,
              color: cs.primary,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              style: TextStyle(
                fontSize: 11,
                color: cs.onSurfaceVariant.withValues(alpha: 0.7),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LayerTile extends StatelessWidget {
  const _LayerTile({
    required this.layer,
    required this.color,
    required this.isOn,
    required this.onToggle,
    required this.cs,
  });

  final _LayerEntry layer;
  final Color color;
  final bool isOn;
  final VoidCallback onToggle;
  final ColorScheme cs;

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      contentPadding: EdgeInsets.zero,
      secondary: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: isOn
              ? color.withValues(alpha: 0.15)
              : cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          layer.icon,
          color: isOn ? color : cs.onSurfaceVariant.withValues(alpha: 0.5),
          size: 20,
        ),
      ),
      title: Text(
        layer.label,
        style: TextStyle(
          fontWeight: isOn ? FontWeight.w600 : FontWeight.normal,
          color: isOn ? null : cs.onSurfaceVariant,
        ),
      ),
      value: isOn,
      activeTrackColor: color,
      onChanged: (_) => onToggle(),
    );
  }
}

class _LayerEntry {
  const _LayerEntry(this.key, this.label, this.icon);
  final String key;
  final String label;
  final IconData icon;
}
