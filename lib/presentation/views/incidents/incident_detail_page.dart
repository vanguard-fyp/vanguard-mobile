import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import 'package:vanguard_mobile/core/theme/app_semantic_colors.dart';
import 'package:vanguard_mobile/core/theme/severity_colors.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';
import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';
import 'package:vanguard_mobile/data/static/safety_guide_data.dart';
import 'package:vanguard_mobile/domain/incidents/my_reports_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/status_timeline.dart';


/// Full detail view for a single [LocalIncident].
///
/// Fetches the incident by id, shows loading / error / content states, and
/// live-polls for status changes via a locally-owned [MyReportsCubit].
class IncidentDetailPage extends StatefulWidget {
  const IncidentDetailPage({super.key, required this.incidentId});

  final String incidentId;

  @override
  State<IncidentDetailPage> createState() => _IncidentDetailPageState();
}

class _IncidentDetailPageState extends State<IncidentDetailPage> {
  final _service = IncidentService();
  late final MyReportsCubit _reportsCubit;

  LocalIncident? _incident;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _reportsCubit = MyReportsCubit(_service, FlutterLocalNotificationsPlugin())
      ..startPolling(widget.incidentId);
    _load();
  }

  @override
  void dispose() {
    _reportsCubit.stopPolling();
    _reportsCubit.close();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final incident = await _service.fetchById(widget.incidentId);
      if (!mounted) return;
      setState(() {
        _incident = incident;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocProvider.value(
      value: _reportsCubit,
      child: Scaffold(
        appBar: AppBar(title: Text(_incident?.displayId ?? 'Incident'), leading: GestureDetector(
          child: Icon(Icons.chevron_left),
          onTap: () => context.pop(),
        ),),
        body: BlocListener<MyReportsCubit, MyReportsState>(
          listenWhen: (prev, curr) =>
              curr.polledReport != null &&
              curr.polledReport != prev.polledReport,
          listener: (context, state) {
            final polled = state.polledReport;
            if (polled != null && polled.id == widget.incidentId) {
              setState(() => _incident = polled);
            }
          },
          child: _buildBody(context),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return _ErrorState(message: _error!, onRetry: _load);
    }
    final incident = _incident;
    if (incident == null) {
      return _ErrorState(message: 'Incident not found.', onRetry: _load);
    }
    return _IncidentContent(incident: incident);
  }
}

// ── Content ─────────────────────────────────────────────────────────────────

class _IncidentContent extends StatelessWidget {
  const _IncidentContent({required this.incident});

  final LocalIncident incident;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return TweenAnimationBuilder<double>(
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
          // Title + badges
          Text(
            incident.title,
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _SeverityBadge(severity: incident.severity),
              _StatusChip(status: incident.status),
              _TypePill(type: incident.type),
            ],
          ),
          const SizedBox(height: 20),

          // AI priority gauge + key stats
          _OverviewCard(incident: incident),
          const SizedBox(height: 16),

          if ((incident.description ?? '').isNotEmpty) ...[
            _SectionCard(
              icon: Icons.notes_rounded,
              title: 'Description',
              child: Text(
                incident.description!,
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
              ),
            ),
            const SizedBox(height: 16),
          ],

          _SectionCard(
            icon: Icons.place_rounded,
            title: 'Location',
            child: _LocationBody(incident: incident),
          ),
          const SizedBox(height: 16),

          if (incident.mediaUrls.isNotEmpty) ...[
            _SectionCard(
              icon: Icons.photo_library_rounded,
              title: 'Incident Photos & Media',
              child: _MediaStrip(urls: incident.mediaUrls),
            ),
            const SizedBox(height: 16),
          ],

          _SectionCard(
            icon: Icons.timeline_rounded,
            title: 'Status Timeline',
            child: StatusTimeline(events: _timelineFor(incident)),
          ),
          const SizedBox(height: 16),

          _SafetyGuidelinesSection(disasterType: incident.type),
        ],
      ),
    );
  }


  List<TimelineEvent> _timelineFor(LocalIncident incident) {
    return [
      TimelineEvent(
        label: 'Report submitted',
        time: incident.timestamp,
        status: 'Pending',
      ),
      TimelineEvent(
        label: _statusHeadline(incident.status),
        time: DateTime.now(),
        status: incident.status,
      ),
    ];
  }

  String _statusHeadline(String status) {
    switch (status.toLowerCase().trim()) {
      case 'active':
        return 'Marked active';
      case 'responding':
        return 'Response team assigned';
      case 'resolved':
        return 'Incident resolved';
      case 'rejected':
        return 'Report rejected';
      case 'pending':
      default:
        return 'Awaiting review';
    }
  }
}

// ── Overview card (AI gauge + stats) ─────────────────────────────────────────

class _OverviewCard extends StatelessWidget {
  const _OverviewCard({required this.incident});

  final LocalIncident incident;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            _AiScoreGauge(score: incident.aiPriorityScore),
            const SizedBox(width: 20),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _StatRow(
                    icon: Icons.people_alt_rounded,
                    label: 'Affected population',
                    value: incident.affectedPopulation != null
                        ? NumberFormat.decimalPattern().format(
                            incident.affectedPopulation,
                          )
                        : 'Unknown',
                  ),
                  const SizedBox(height: 12),
                  _StatRow(
                    icon: Icons.schedule_rounded,
                    label: 'Reported',
                    value: DateFormat(
                      'd MMM yyyy · h:mm a',
                    ).format(incident.timestamp),
                  ),
                  const SizedBox(height: 12),
                  _StatRow(
                    icon: Icons.tag_rounded,
                    label: 'Reference',
                    value: incident.displayId,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatRow extends StatelessWidget {
  const _StatRow({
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
        Icon(icon, size: 18, color: theme.colorScheme.onSurfaceVariant),
        const SizedBox(width: 10),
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

/// Circular gauge for the AI priority score (0–100).
///
/// Colour bands: success (≤40), warning (41–70), error (>70).
class _AiScoreGauge extends StatelessWidget {
  const _AiScoreGauge({required this.score});

  final int? score;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sem = AppSemanticColors.of(context);
    final value = (score ?? 0).clamp(0, 100);

    final Color color;
    if (score == null) {
      color = theme.colorScheme.onSurfaceVariant;
    } else if (value <= 40) {
      color = sem.success;
    } else if (value <= 70) {
      color = sem.warning;
    } else {
      color = theme.colorScheme.error;
    }

    return SizedBox(
      width: 96,
      height: 96,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: score == null ? 0 : value / 100),
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeOutCubic,
        builder: (context, animatedValue, _) {
          return Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                width: 96,
                height: 96,
                child: CircularProgressIndicator(
                  value: animatedValue,
                  strokeWidth: 8,
                  backgroundColor: color.withValues(alpha: 0.15),
                  valueColor: AlwaysStoppedAnimation<Color>(color),
                  strokeCap: StrokeCap.round,
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    score == null ? '—' : '$value',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: color,
                    ),
                  ),
                  Text(
                    'AI score',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }
}

// ── Location & media ─────────────────────────────────────────────────────────

class _LocationBody extends StatelessWidget {
  const _LocationBody({required this.incident});

  final LocalIncident incident;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final parts = <String>[
      if (incident.location.isNotEmpty) incident.location,
      if ((incident.district ?? '').isNotEmpty) incident.district!,
      if ((incident.state ?? '').isNotEmpty) incident.state!,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          parts.isEmpty ? 'Location unavailable' : parts.join(', '),
          style: theme.textTheme.bodyMedium?.copyWith(height: 1.4),
        ),
        if (incident.lat != null && incident.lng != null) ...[
          const SizedBox(height: 6),
          Text(
            '${incident.lat!.toStringAsFixed(4)}, '
            '${incident.lng!.toStringAsFixed(4)}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }
}

class _MediaStrip extends StatelessWidget {
  const _MediaStrip({required this.urls});

  final List<String> urls;

  bool _isNetworkUrl(String url) =>
      url.startsWith('http://') || url.startsWith('https://');

  void _showEnlargedImage(BuildContext context, String url) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          alignment: Alignment.center,
          children: [
            InteractiveViewer(
              clipBehavior: Clip.none,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: _isNetworkUrl(url)
                    ? Image.network(url, fit: BoxFit.contain)
                    : Image.file(File(url), fit: BoxFit.contain),
              ),
            ),
            Positioned(
              top: 10,
              right: 10,
              child: IconButton(
                style: IconButton.styleFrom(
                  backgroundColor: Colors.black54,
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.close_rounded),
                onPressed: () => Navigator.pop(ctx),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 120,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: urls.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, index) {
          final url = urls[index];
          final isNetwork = _isNetworkUrl(url);

          return GestureDetector(
            onTap: () => _showEnlargedImage(context, url),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: isNetwork
                  ? Image.network(
                      url,
                      width: 160,
                      height: 120,
                      fit: BoxFit.cover,
                      loadingBuilder: (context, child, progress) {
                        if (progress == null) return child;
                        return Container(
                          width: 160,
                          height: 120,
                          color: theme.colorScheme.surfaceContainerHighest,
                          child: const Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        );
                      },
                      errorBuilder: (context, _, _) => Container(
                        width: 160,
                        height: 120,
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: Icon(
                          Icons.broken_image_rounded,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : Image.file(
                      File(url),
                      width: 160,
                      height: 120,
                      fit: BoxFit.cover,
                      errorBuilder: (context, _, _) => Container(
                        width: 160,
                        height: 120,
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: Icon(
                          Icons.broken_image_rounded,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
            ),
          );
        },
      ),
    );
  }
}

class _SafetyGuidelinesSection extends StatelessWidget {
  const _SafetyGuidelinesSection({required this.disasterType});

  final String disasterType;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final guide = SafetyGuideData.get(disasterType) ?? SafetyGuideData.get('Flood');

    if (guide == null) return const SizedBox.shrink();

    return _SectionCard(
      icon: Icons.shield_rounded,
      title: 'Actionable Safety Guidelines',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Recommended emergency protocol for $disasterType situations:',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 12),
          for (final phase in guide.phases) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: cs.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: phase.label == 'During'
                              ? const Color(0xFFEF4444).withValues(alpha: 0.15)
                              : cs.primaryContainer,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          phase.label.toUpperCase(),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: phase.label == 'During'
                                ? const Color(0xFFDC2626)
                                : cs.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Phase Guidance',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: cs.onSurface,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  for (final step in phase.steps.take(2))
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('• ', style: TextStyle(color: cs.primary, fontWeight: FontWeight.bold)),
                          Expanded(
                            child: Text(
                              step,
                              style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 6),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () {
                final encoded = Uri.encodeComponent(guide.disasterType);
                context.push('/safety-guide/$encoded');
              },
              icon: const Icon(Icons.menu_book_rounded, size: 18),
              label: Text('Open Full ${guide.disasterType} Safety Guide'),
              style: OutlinedButton.styleFrom(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}


// ── Badges & chips ────────────────────────────────────────────────────────────

class _SeverityBadge extends StatelessWidget {
  const _SeverityBadge({required this.severity});

  final String severity;

  @override
  Widget build(BuildContext context) {
    final color = severityColor(context, severity);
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
          Icon(Icons.warning_amber_rounded, size: 14, color: color),
          const SizedBox(width: 6),
          Text(
            severity.isEmpty ? 'Unknown' : severity,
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

class _StatusChip extends StatelessWidget {
  const _StatusChip({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final color = statusColor(context, status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            status.isEmpty ? 'Unknown' : status,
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

class _TypePill extends StatelessWidget {
  const _TypePill({required this.type});

  final String type;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (type.isEmpty) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.secondaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        type,
        style: theme.textTheme.labelMedium?.copyWith(
          color: theme.colorScheme.onSecondaryContainer,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

// ── Section scaffold ──────────────────────────────────────────────────────────

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.icon,
    required this.title,
    required this.child,
  });

  final IconData icon;
  final String title;
  final Widget child;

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
                Icon(icon, size: 18, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            child,
          ],
        ),
      ),
    );
  }
}

// ── Error state ───────────────────────────────────────────────────────────────

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.cloud_off_rounded,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: 16),
            Text(
              'Couldn\u2019t load this incident',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}
