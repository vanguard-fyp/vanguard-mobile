import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:vanguard_mobile/core/theme/severity_colors.dart';
import 'package:vanguard_mobile/data/model/incidents/gdacs_event.dart';

/// Read-only detail view for a global GDACS disaster [event].
class GdacsDetailPage extends StatelessWidget {
  const GdacsDetailPage({super.key, required this.event});

  final GdacsEvent event;

  @override
  Widget build(BuildContext context) {
    final hasLink = (event.link ?? '').isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Global Alert')),
      body: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: 1),
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOut,
        builder: (context, t, child) => Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * 12),
            child: child,
          ),
        ),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          children: [
            _Header(event: event),
            const SizedBox(height: 20),
            _DetailCard(event: event),
            const SizedBox(height: 16),
            _DescriptionCard(description: event.description),
          ],
        ),
      ),
      bottomNavigationBar: hasLink
          ? SafeArea(
              minimum: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: FilledButton.icon(
                onPressed: () => _openGdacs(context),
                icon: const Icon(Icons.open_in_new_rounded),
                label: const Text('Open GDACS Page'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                ),
              ),
            )
          : null,
    );
  }

  Future<void> _openGdacs(BuildContext context) async {
    final link = event.link;
    if (link == null || link.isEmpty) return;
    final uri = Uri.parse(link);
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the GDACS page.')),
      );
    }
  }
}

// ── Header ─────────────────────────────────────────────────────────────────

class _Header extends StatelessWidget {
  const _Header({required this.event});

  final GdacsEvent event;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = alertLevelColor(context, event.alertLevel);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Icon(event.eventIcon, size: 30, color: color),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                event.title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 8),
              _AlertBadge(alertLevel: event.alertLevel, color: color),
            ],
          ),
        ),
      ],
    );
  }
}

class _AlertBadge extends StatelessWidget {
  const _AlertBadge({required this.alertLevel, required this.color});

  final String? alertLevel;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final label = (alertLevel == null || alertLevel!.isEmpty)
        ? 'Advisory'
        : '${alertLevel![0].toUpperCase()}${alertLevel!.substring(1)} alert';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.public_rounded, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Detail rows card ─────────────────────────────────────────────────────────

class _DetailCard extends StatelessWidget {
  const _DetailCard({required this.event});

  final GdacsEvent event;

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('d MMM yyyy · h:mm a');
    final rows = <(IconData, String, String)>[
      if ((event.eventType ?? '').isNotEmpty)
        (Icons.category_rounded, 'Event type', event.eventType!),
      if ((event.affectedCountries ?? '').isNotEmpty)
        (Icons.flag_rounded, 'Affected countries', event.affectedCountries!),
      (Icons.event_rounded, 'Reported', dateFmt.format(event.date)),
      (
        Icons.my_location_rounded,
        'Coordinates',
        '${event.lat.toStringAsFixed(3)}, ${event.lon.toStringAsFixed(3)}',
      ),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            for (var i = 0; i < rows.length; i++) ...[
              _DetailRow(
                icon: rows[i].$1,
                label: rows[i].$2,
                value: rows[i].$3,
              ),
              if (i != rows.length - 1) const Divider(height: 24),
            ],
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
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: theme.colorScheme.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── Description card ─────────────────────────────────────────────────────────

class _DescriptionCard extends StatelessWidget {
  const _DescriptionCard({required this.description});

  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.description_rounded,
                  size: 18,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  'Details',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              description.isEmpty
                  ? 'No further details are available for this alert.'
                  : description,
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}
