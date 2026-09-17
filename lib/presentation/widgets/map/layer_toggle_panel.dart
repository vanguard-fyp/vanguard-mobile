import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vanguard_mobile/core/theme/app_semantic_colors.dart';
import 'package:vanguard_mobile/domain/map/map_data_cubit.dart';

/// A compact panel of switches allowing the user to toggle the visibility of
/// each map layer. Reflects and mutates [MapDataCubit.state.visibleLayers].
///
/// Layer keys map to: `incidents`, `Shelter`, `Hospital`, `LogisticsHub`,
/// `RoadClosure`.
class LayerTogglePanel extends StatelessWidget {
  const LayerTogglePanel({super.key});

  static const List<_LayerEntry> _layers = [
    _LayerEntry('incidents', 'Active Incidents', Icons.warning_amber_rounded),
    _LayerEntry('affectedAreas', 'Affected Areas', Icons.crisis_alert_rounded),
    _LayerEntry('evacRoutes', 'Evacuation Routes', Icons.route_rounded),
    _LayerEntry('Shelter', 'Shelter', Icons.home_rounded),
    _LayerEntry('Hospital', 'Hospital', Icons.local_hospital_rounded),
    _LayerEntry('LogisticsHub', 'Logistics Hub', Icons.local_shipping_rounded),
    _LayerEntry('RoadClosure', 'Road Closure', Icons.do_not_disturb_on_rounded),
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
      case 'Shelter':
        return sem.success;
      case 'Hospital':
        return cs.primary;
      case 'LogisticsHub':
        return sem.warning;
      case 'RoadClosure':
        return cs.error;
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
                    Icon(Icons.layers_rounded, color: cs.primary),
                    const SizedBox(width: 12),
                    Text(
                      'Map Layers',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final layer in _layers)
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    secondary: Icon(
                      layer.icon,
                      color: _colorFor(context, layer.key),
                    ),
                    title: Text(layer.label),
                    value: state.visibleLayers.contains(layer.key),
                    activeThumbColor: cs.primary,
                    onChanged: (_) => cubit.toggleLayer(layer.key),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _LayerEntry {
  const _LayerEntry(this.key, this.label, this.icon);
  final String key;
  final String label;
  final IconData icon;
}
