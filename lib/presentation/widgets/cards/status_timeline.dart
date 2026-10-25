import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'package:vanguard_mobile/core/theme/app_semantic_colors.dart';
import 'package:vanguard_mobile/core/utils/myr_time.dart';

/// A single event on a [StatusTimeline].
class TimelineEvent {
  const TimelineEvent({
    required this.label,
    required this.time,
    required this.status,
  });

  final String label;
  final DateTime time;
  final String status; // Active | Pending | Responding | Resolved | Rejected
}

/// Returns the semantic colour for an incident lifecycle [status].
///
/// Mapping (all sourced from the active theme — no hardcoded colours):
/// - `Active`     → warning
/// - `Pending`    → onSurfaceVariant
/// - `Responding` → primary
/// - `Resolved`   → success
/// - `Rejected`   → error
Color statusColor(BuildContext context, String status) {
  final cs = Theme.of(context).colorScheme;
  final sem = AppSemanticColors.of(context);
  switch (status.toLowerCase().trim()) {
    case 'verified':
      return const Color(0xFF2563EB); // Royal Blue
    case 'active':
      return sem.warning;
    case 'responding':
      return cs.primary;
    case 'resolved':
      return sem.success;
    case 'rejected':
      return cs.error;
    case 'pending':
    default:
      return cs.onSurfaceVariant;
  }
}

/// A vertical, chronologically ordered timeline of incident status changes.
///
/// Events are sorted ascending by [TimelineEvent.time]. Each node renders a
/// coloured dot (keyed to its status), a connecting line to the next node, the
/// event label and a formatted timestamp. The most recent event is emphasised.
class StatusTimeline extends StatelessWidget {
  const StatusTimeline({super.key, required this.events});

  final List<TimelineEvent> events;

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) return const SizedBox.shrink();

    final sorted = [...events]..sort((a, b) => a.time.compareTo(b.time));
    final dateFmt = DateFormat('d MMM yyyy · h:mm a');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < sorted.length; i++)
          _TimelineNode(
            event: sorted[i],
            isFirst: i == 0,
            isLast: i == sorted.length - 1,
            isLatest: i == sorted.length - 1,
            formattedTime: dateFmt.format(sorted[i].time.myr),
          ),
      ],
    );
  }
}

class _TimelineNode extends StatelessWidget {
  const _TimelineNode({
    required this.event,
    required this.isFirst,
    required this.isLast,
    required this.isLatest,
    required this.formattedTime,
  });

  final TimelineEvent event;
  final bool isFirst;
  final bool isLast;
  final bool isLatest;
  final String formattedTime;

  static const double _railWidth = 28;
  static const double _dotSize = 14;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = statusColor(context, event.status);

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Rail: connecting line + dot ──────────────────────────────
          SizedBox(
            width: _railWidth,
            child: Column(
              children: [
                // Top segment (hidden for the first node).
                Expanded(
                  child: Center(
                    child: Container(
                      width: 2,
                      color: isFirst
                          ? Colors.transparent
                          : theme.colorScheme.outlineVariant,
                    ),
                  ),
                ),
                _Dot(color: color, emphasised: isLatest),
                // Bottom segment (hidden for the last node).
                Expanded(
                  child: Center(
                    child: Container(
                      width: 2,
                      color: isLast
                          ? Colors.transparent
                          : theme.colorScheme.outlineVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // ── Content ──────────────────────────────────────────────────
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.label,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: isLatest ? FontWeight.w700 : FontWeight.w600,
                      color: isLatest ? color : theme.colorScheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    formattedTime,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color, required this.emphasised});

  final Color color;
  final bool emphasised;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      curve: Curves.easeOut,
      width: _TimelineNode._dotSize,
      height: _TimelineNode._dotSize,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(
          color: Theme.of(context).colorScheme.surface,
          width: 2,
        ),
        boxShadow: emphasised
            ? [
                BoxShadow(
                  color: color.withValues(alpha: 0.45),
                  blurRadius: 8,
                  spreadRadius: 1,
                ),
              ]
            : null,
      ),
    );
  }
}
