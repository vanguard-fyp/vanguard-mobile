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
        appBar: AppBar(
          title: Text(_incident?.displayId ?? 'Incident'),
          leading: GestureDetector(
            child: Icon(Icons.chevron_left),
            onTap: () => context.pop(),
          ),
        ),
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
    final cs = theme.colorScheme;
    final sevColor = severityColor(context, incident.severity);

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
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
        children: [
          // ── Header Card ──────────────────────────────────────────
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: sevColor.withValues(alpha: 0.3),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: cs.shadow.withValues(alpha: 0.04),
                  blurRadius: 16,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top row badges
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _SeverityBadge(severity: incident.severity),
                    _StatusChip(status: incident.status),
                    _TypePill(type: incident.type),
                  ],
                ),
                const SizedBox(height: 14),

                // Incident Title
                Text(
                  incident.title,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1.25,
                  ),
                ),
                const SizedBox(height: 8),

                // Reference ID and time
                Row(
                  children: [
                    Icon(
                      Icons.tag_rounded,
                      size: 14,
                      color: cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      incident.displayId,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    Icon(
                      Icons.schedule_rounded,
                      size: 14,
                      color: cs.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      DateFormat('d MMM yyyy · h:mm a')
                          .format(incident.timestamp),
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // AI priority gauge + key stats
          _OverviewCard(incident: incident),
          const SizedBox(height: 16),

          if ((incident.description ?? '').isNotEmpty) ...[
            _SectionCard(
              icon: Icons.notes_rounded,
              title: 'Description',
              child: Text(
                incident.description!,
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.6,
                  color: cs.onSurface.withValues(alpha: 0.9),
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],

          _SectionCard(
            icon: Icons.place_rounded,
            title: 'Location & Region',
            child: _LocationBody(incident: incident),
          ),
          const SizedBox(height: 16),

          if (incident.mediaUrls.isNotEmpty) ...[
            _SectionCard(
              icon: Icons.photo_library_rounded,
              title: 'Incident Photos & Media (${incident.mediaUrls.length})',
              child: _MediaStrip(urls: incident.mediaUrls),
            ),
            const SizedBox(height: 16),
          ],

          _SectionCard(
            icon: Icons.timeline_rounded,
            title: 'Status Timeline',
            child: StatusTimeline(events: _timelineFor(incident)),
          ),
        ],
      ),
    );
  }

  List<TimelineEvent> _timelineFor(LocalIncident incident) {
    final events = <TimelineEvent>[
      TimelineEvent(
        label: 'Report submitted by citizen',
        time: incident.timestamp,
        status: 'Pending',
      ),
    ];

    final isVerified =
        incident.verified ||
        incident.verifiedAt != null ||
        incident.verifiedBy != null ||
        [
          'active',
          'responding',
          'resolved',
        ].contains(incident.status.toLowerCase().trim());

    if (isVerified) {
      final verifiedTime =
          incident.verifiedAt ??
          incident.timestamp.add(const Duration(minutes: 6));
      events.add(
        TimelineEvent(
          label: incident.verifiedBy != null
              ? 'Verified by ${incident.verifiedBy}'
              : 'Verified by Authority',
          time: verifiedTime,
          status: 'Verified',
        ),
      );
    }

    final statusLower = incident.status.toLowerCase().trim();
    if (statusLower == 'responding' || statusLower == 'resolved') {
      final deployTime = incident.verifiedAt != null
          ? incident.verifiedAt!.add(const Duration(minutes: 12))
          : incident.timestamp.add(const Duration(minutes: 18));
      events.add(
        TimelineEvent(
          label: 'Response team dispatched',
          time: deployTime,
          status: 'Responding',
        ),
      );
    }

    if (statusLower == 'resolved') {
      events.add(
        TimelineEvent(
          label: 'Incident resolved & safe',
          time:
              incident.resolvedAt ??
              (incident.verifiedAt != null
                  ? incident.verifiedAt!.add(const Duration(minutes: 45))
                  : incident.timestamp.add(const Duration(hours: 1))),
          status: 'Resolved',
        ),
      );
    } else if (statusLower == 'rejected') {
      events.add(
        TimelineEvent(
          label: 'Report reviewed & dismissed',
          time: incident.timestamp.add(const Duration(minutes: 10)),
          status: 'Rejected',
        ),
      );
    } else if (statusLower == 'active' && isVerified) {
      events.add(
        TimelineEvent(
          label: 'Active incident monitoring',
          time: incident.verifiedAt != null
              ? incident.verifiedAt!.add(const Duration(minutes: 8))
              : incident.timestamp.add(const Duration(minutes: 15)),
          status: 'Active',
        ),
      );
    }

    return events;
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
                    value: DateFormat('d MMM yyyy · h:mm a')
                        .format(incident.timestamp),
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
    final cs = theme.colorScheme;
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
          style: theme.textTheme.bodyMedium?.copyWith(
            height: 1.4,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            if ((incident.postcode ?? '').isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.markunread_mailbox_rounded,
                      size: 13,
                      color: cs.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Postcode: ${incident.postcode}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: cs.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            if (incident.lat != null && incident.lng != null)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: cs.surfaceContainerHigh,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.gps_fixed_rounded,
                      size: 13,
                      color: cs.secondary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      '${incident.lat!.toStringAsFixed(4)}, ${incident.lng!.toStringAsFixed(4)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: cs.onSurfaceVariant,
                        fontFamily: 'monospace',
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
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
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: color, fontWeight: FontWeight.w700),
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
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: color.withValues(alpha: 0.4),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          status != 'Unverified'
              ? Icon(
                  status == "Resolved"
                      ? Icons.check_circle_rounded
                      : Icons.verified_rounded,
                  size: 14,
                  color: color,
                )
              : const SizedBox.shrink(),
          const SizedBox(width: 4),
          Text(
            status,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: color,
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
