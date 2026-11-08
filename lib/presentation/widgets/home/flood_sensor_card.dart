import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/data/model/iot/sensor_alert_packet.dart';
import 'package:vanguard_mobile/domain/iot/flood_sensor_cubit.dart';

/// Nearby flood sensors on Home, with or without internet. Appears only once a
/// sensor has been heard; listening is turned on in Profile.
class FloodSensorCard extends StatelessWidget {
  const FloodSensorCard({super.key, required this.pagePadding});

  final double pagePadding;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FloodSensorCubit, FloodSensorState>(
      builder: (context, state) {
        if (state.nodes.isEmpty) return const SizedBox.shrink();
        final palette = HomePalette.of(context);
        final critical = state.nodes.values.any(
          (node) =>
              !state.isLost(node) &&
              node.packet.status == SensorStatus.critical,
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(pagePadding, 0, pagePadding, 16),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: critical ? AppColors.urgencyRed : palette.border,
                width: critical ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(
                      radius: 20,
                      backgroundColor: palette.disc,
                      child: Icon(
                        Icons.sensors_rounded,
                        color: palette.discIcon,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            critical ? 'Flood alarm' : 'Flood sensors nearby',
                            style: TextStyle(
                              color: critical
                                  ? AppColors.urgencyRed
                                  : palette.ink,
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            critical
                                ? 'Move to higher ground now'
                                : 'Heard directly, no internet needed',
                            style: TextStyle(
                              color: palette.inkSoft,
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                for (final node in state.nodes.values) ...[
                  const SizedBox(height: 12),
                  _SensorRow(node: node, lost: state.isLost(node)),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _SensorRow extends StatelessWidget {
  const _SensorRow({required this.node, required this.lost});

  final FloodSensorNode node;
  final bool lost;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final packet = node.packet;
    final (label, color) = lost
        ? ('Signal lost', palette.inkSoft)
        : switch (packet.status) {
            SensorStatus.normal => ('Normal', AppColors.successGreen),
            SensorStatus.warning => ('Warning', AppColors.cautionAmber),
            SensorStatus.critical => ('Critical', AppColors.urgencyRed),
            SensorStatus.fault => ('Sensor fault', AppColors.cautionAmber),
          };
    final level = lost || packet.status == SensorStatus.fault
        ? 'No current reading'
        : '${(packet.levelMm / 10).toStringAsFixed(1)} cm of water';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Sensor ${packet.nodeId}: $level',
              style: TextStyle(color: palette.ink, fontSize: 13),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
