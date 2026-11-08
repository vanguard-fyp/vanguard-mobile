import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/domain/iot/sos_relay_cubit.dart';

/// Where an SOS sent through a flood sensor has got to. Sent to the sensor and
/// received by officers are different steps, so nobody assumes help is coming
/// before it is confirmed.
class SosRelayStatusCard extends StatelessWidget {
  const SosRelayStatusCard({super.key, required this.padding});

  final EdgeInsets padding;

  static ({String title, String detail, IconData icon, Color color}) _content(
    SosRelayState state,
    HomePalette palette,
  ) => switch (state.stage) {
    SosRelayStage.searching || SosRelayStage.idle => (
      title: 'Looking for a flood sensor',
      detail: 'It can pass on your SOS with no internet.',
      icon: Icons.sensors_rounded,
      color: palette.discIcon,
    ),
    SosRelayStage.sending => (
      title: 'Sending your SOS to the sensor',
      detail: 'Stay close to it.',
      icon: Icons.sensors_rounded,
      color: palette.discIcon,
    ),
    SosRelayStage.sentToSensor => (
      title: 'Sent to sensor, not yet confirmed',
      detail:
          'It keeps trying to reach officers, but they may not have this yet. '
          'Call 999 if you can.',
      icon: Icons.schedule_rounded,
      color: AppColors.cautionAmber,
    ),
    SosRelayStage.delivered => (
      title: 'Received by officers',
      detail: state.reference == null
          ? 'Your SOS is with the response team.'
          : 'Your SOS is with the response team: ${state.reference}',
      icon: Icons.check_circle_rounded,
      color: AppColors.successGreen,
    ),
    SosRelayStage.noSensor => (
      title: 'No flood sensor nearby',
      detail: 'Your SOS could not go through a sensor. Call 999 if you can.',
      icon: Icons.sensors_off_rounded,
      color: palette.inkSoft,
    ),
    SosRelayStage.failed => (
      title: 'Could not send through the sensor',
      detail: 'Officers have not received it this way. Call 999 if you can.',
      icon: Icons.error_rounded,
      color: AppColors.criticalBrick,
    ),
  };

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<SosRelayCubit, SosRelayState>(
      builder: (context, state) {
        if (state.stage == SosRelayStage.idle) return const SizedBox.shrink();
        final palette = HomePalette.of(context);
        final content = _content(state, palette);
        final working =
            state.stage == SosRelayStage.searching ||
            state.stage == SosRelayStage.sending;
        return Padding(
          padding: padding,
          child: Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: content.color),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                working
                    ? SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: content.color,
                        ),
                      )
                    : Icon(content.icon, color: content.color, size: 22),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        content.title,
                        style: TextStyle(
                          color: palette.ink,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        content.detail,
                        style: TextStyle(
                          color: palette.inkSoft,
                          fontSize: 12.5,
                        ),
                      ),
                    ],
                  ),
                ),
                if (!working)
                  IconButton(
                    tooltip: 'Dismiss',
                    onPressed: context.read<SosRelayCubit>().dismiss,
                    icon: Icon(
                      Icons.close_rounded,
                      color: palette.inkSoft,
                      size: 18,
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
