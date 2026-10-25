import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/app_tints.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';
import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';
import 'package:vanguard_mobile/domain/incidents/my_reports_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/home/hazard_art.dart';
import 'package:vanguard_mobile/presentation/widgets/home/trending_incident_cards.dart';
import 'package:vanguard_mobile/presentation/widgets/skeleton/skeleton_box.dart';
import 'package:vanguard_mobile/core/utils/myr_time.dart';

/// Full detail view for a single [LocalIncident].
///
/// Fetches the incident by id, shows loading / error / content states, and
/// live-polls for status changes via a locally-owned [MyReportsCubit].
///
/// Layout: a photo / hazard-art hero with the title on it, three key facts,
/// then white cards for what happened, where, photos and progress.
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
    final palette = HomePalette.of(context);
    return BlocProvider.value(
      value: _reportsCubit,
      child: Scaffold(
        backgroundColor: palette.background,
        appBar: AppBar(
          backgroundColor: palette.background,
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          leading: IconButton(
            tooltip: 'Back',
            icon: Icon(Icons.chevron_left, color: palette.ink),
            onPressed: () => context.pop(),
          ),
          title: Text(
            _incident?.displayId ?? 'Incident',
            style: TextStyle(
              color: palette.ink,
              fontSize: 18,
              fontWeight: FontWeight.w700,
            ),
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
    if (_loading) return const _DetailSkeleton();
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

// ── Helpers ──────────────────────────────────────────────────────────────────

IconData _hazardIcon(String type) => switch (type.toLowerCase()) {
  'flood' || 'flash flood' => Icons.water_rounded,
  'landslide' => Icons.terrain_rounded,
  'forest fire' || 'fire' => Icons.local_fire_department_rounded,
  'haze' => Icons.blur_on_rounded,
  'severe storm' || 'storm' || 'thunderstorm' => Icons.thunderstorm_rounded,
  'earthquake' => Icons.public_rounded,
  'tsunami' => Icons.waves_rounded,
  _ => Icons.warning_amber_rounded,
};

/// Status tone from the shared tint family (works in light and dark).
AppTint _statusTint(BuildContext context, String status) =>
    switch (status.toLowerCase().trim()) {
      'resolved' => AppTint.of(context, AppTone.aid),
      'responding' => AppTint.of(context, AppTone.assist),
      'active' || 'verified' => AppTint.of(context, AppTone.brand),
      'rejected' => AppTint(
        HomePalette.of(context).surfaceAlt,
        HomePalette.of(context).inkSoft,
      ),
      _ => AppTint.of(context, AppTone.caution),
    };

String _ago(DateTime t) {
  final d = DateTime.now().difference(t);
  if (d.inMinutes < 1) return 'Just now';
  if (d.inMinutes < 60) return '${d.inMinutes} min ago';
  if (d.inHours < 24) return '${d.inHours} h ago';
  if (d.inDays < 7) return '${d.inDays} d ago';
  return DateFormat('d MMM').format(t.myr);
}

bool _isNetworkUrl(String url) =>
    url.startsWith('http://') || url.startsWith('https://');

// ── Content ─────────────────────────────────────────────────────────────────

class _IncidentContent extends StatelessWidget {
  const _IncidentContent({required this.incident});

  final LocalIncident incident;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);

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
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        children: [
          _Hero(incident: incident),
          const SizedBox(height: 14),
          _FactsRow(incident: incident),
          if ((incident.description ?? '').isNotEmpty) ...[
            const SizedBox(height: 22),
            const _SectionLabel('What happened'),
            const SizedBox(height: 10),
            _WhiteCard(
              child: Text(
                incident.description!,
                style: TextStyle(
                  fontSize: 14.5,
                  height: 1.55,
                  color: palette.ink,
                ),
              ),
            ),
          ],
          const SizedBox(height: 22),
          const _SectionLabel('Location'),
          const SizedBox(height: 10),
          _LocationCard(incident: incident),
          if (incident.mediaUrls.isNotEmpty) ...[
            const SizedBox(height: 22),
            _SectionLabel('Photos (${incident.mediaUrls.length})'),
            const SizedBox(height: 10),
            _MediaStrip(urls: incident.mediaUrls),
          ],
          const SizedBox(height: 22),
          const _SectionLabel('Progress'),
          const SizedBox(height: 10),
          _WhiteCard(child: _Timeline(steps: _timelineFor(incident))),
        ],
      ),
    );
  }

  List<_Step> _timelineFor(LocalIncident incident) {
    final events = <_Step>[
      _Step('Reported by a citizen', incident.timestamp, Icons.flag_rounded),
    ];

    final statusLower = incident.status.toLowerCase().trim();
    final isVerified =
        incident.verified ||
        incident.verifiedAt != null ||
        incident.verifiedBy != null ||
        ['active', 'responding', 'resolved'].contains(statusLower);

    if (isVerified) {
      events.add(
        _Step(
          incident.verifiedBy != null
              ? 'Verified by ${incident.verifiedBy}'
              : 'Verified by the authorities',
          incident.verifiedAt ??
              incident.timestamp.add(const Duration(minutes: 6)),
          Icons.verified_rounded,
        ),
      );
    }

    if (statusLower == 'responding' || statusLower == 'resolved') {
      events.add(
        _Step(
          'Response team dispatched',
          incident.verifiedAt != null
              ? incident.verifiedAt!.add(const Duration(minutes: 12))
              : incident.timestamp.add(const Duration(minutes: 18)),
          Icons.local_shipping_rounded,
        ),
      );
    }

    if (statusLower == 'resolved') {
      events.add(
        _Step(
          'Resolved, area safe',
          incident.resolvedAt ??
              (incident.verifiedAt != null
                  ? incident.verifiedAt!.add(const Duration(minutes: 45))
                  : incident.timestamp.add(const Duration(hours: 1))),
          Icons.check_circle_rounded,
        ),
      );
    } else if (statusLower == 'rejected') {
      events.add(
        _Step(
          'Reviewed and dismissed',
          incident.timestamp.add(const Duration(minutes: 10)),
          Icons.do_not_disturb_on_rounded,
        ),
      );
    } else if (statusLower == 'active' && isVerified) {
      events.add(
        _Step(
          'Being monitored',
          incident.verifiedAt != null
              ? incident.verifiedAt!.add(const Duration(minutes: 8))
              : incident.timestamp.add(const Duration(minutes: 15)),
          Icons.visibility_rounded,
        ),
      );
    }

    // What comes next, shown faded, so progress reads at a glance.
    if (!isVerified && statusLower != 'rejected') {
      events.add(_Step('Verification', null, Icons.verified_rounded));
    }
    if (statusLower != 'resolved' && statusLower != 'rejected') {
      events.add(_Step('Resolved', null, Icons.check_circle_rounded));
    }
    return events;
  }
}

// ── Hero ─────────────────────────────────────────────────────────────────────

class _Hero extends StatelessWidget {
  const _Hero({required this.incident});

  final LocalIncident incident;

  @override
  Widget build(BuildContext context) {
    final photo = incident.mediaUrls.firstWhere(
      _isNetworkUrl,
      orElse: () => '',
    );
    final art = HazardArt(
      hazard: incident.type,
      icon: _hazardIcon(incident.type),
      iconSize: 44,
      iconAlignment: Alignment.topRight,
      iconPadding: const EdgeInsets.all(18),
    );
    final tint = _statusTint(context, incident.status);
    final place = [
      if (incident.location.isNotEmpty) incident.location,
      if ((incident.district ?? '').isNotEmpty) incident.district!,
    ].join(', ');

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        height: 210,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (photo.isNotEmpty)
              Image.network(
                photo,
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => art,
              )
            else
              art,
            // Darken the lower half so the title always reads.
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0.35, 1],
                  colors: [
                    Colors.transparent,
                    AppColors.heroNavy.withValues(alpha: 0.88),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      TrendingBadge(label: incident.severity, onImage: true),
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: HomePalette.of(context).surface,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          incident.status,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: tint.ink,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const Spacer(),
                  if (incident.type.isNotEmpty)
                    Text(
                      incident.type.toUpperCase(),
                      style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.75),
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(
                    incident.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                    ),
                  ),
                  if (place.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.place_rounded,
                          size: 14,
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            place,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Key facts ────────────────────────────────────────────────────────────────

class _FactsRow extends StatelessWidget {
  const _FactsRow({required this.incident});

  final LocalIncident incident;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final score = incident.aiPriorityScore;
    final people = incident.affectedPopulation;

    Widget fact(IconData icon, String value, String label, {Widget? lead}) =>
        Expanded(
          child: Column(
            children: [
              lead ??
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: palette.disc,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, size: 20, color: palette.discIcon),
                  ),
              const SizedBox(height: 8),
              Text(
                value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: palette.ink,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(fontSize: 11.5, color: palette.inkSoft),
              ),
            ],
          ),
        );

    Widget divider() => Container(width: 1, height: 52, color: palette.border);

    return _WhiteCard(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      child: Row(
        children: [
          fact(
            Icons.speed_rounded,
            score == null ? '—' : '$score / 100',
            'AI priority',
            lead: _ScoreRing(score: score),
          ),
          divider(),
          fact(
            Icons.people_alt_rounded,
            people == null ? 'Unknown' : NumberFormat.compact().format(people),
            'People affected',
          ),
          divider(),
          fact(Icons.schedule_rounded, _ago(incident.timestamp), 'Reported'),
        ],
      ),
    );
  }
}

/// Small ring for the AI priority score: navy normally, brick when urgent.
class _ScoreRing extends StatelessWidget {
  const _ScoreRing({required this.score});

  final int? score;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final value = (score ?? 0).clamp(0, 100);
    final color = value > 70 ? AppColors.criticalBrick : palette.discIcon;
    return SizedBox.square(
      dimension: 40,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: score == null ? 0 : value / 100),
        duration: const Duration(milliseconds: 800),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: v,
                strokeWidth: 4,
                strokeCap: StrokeCap.round,
                backgroundColor: palette.disc,
                valueColor: AlwaysStoppedAnimation(color),
              ),
            ),
            Icon(Icons.auto_awesome_rounded, size: 16, color: color),
          ],
        ),
      ),
    );
  }
}

// ── Location ─────────────────────────────────────────────────────────────────

class _LocationCard extends StatelessWidget {
  const _LocationCard({required this.incident});

  final LocalIncident incident;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final address = [
      if (incident.location.isNotEmpty) incident.location,
      if ((incident.district ?? '').isNotEmpty) incident.district!,
      if ((incident.state ?? '').isNotEmpty) incident.state!,
      if ((incident.postcode ?? '').isNotEmpty) incident.postcode!,
    ].join(', ');
    final hasCoords = incident.lat != null && incident.lng != null;

    return _WhiteCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: palette.disc,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.place_rounded,
                  size: 20,
                  color: palette.discIcon,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      address.isEmpty ? 'Location unavailable' : address,
                      style: TextStyle(
                        fontSize: 14.5,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                        color: palette.ink,
                      ),
                    ),
                    if (hasCoords) ...[
                      const SizedBox(height: 3),
                      Text(
                        '${incident.lat!.toStringAsFixed(4)}, '
                        '${incident.lng!.toStringAsFixed(4)}',
                        style: TextStyle(
                          fontSize: 12,
                          color: palette.inkSoft,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (hasCoords) ...[
            const SizedBox(height: 14),
            OutlinedButton.icon(
              onPressed: () {
                HapticFeedback.selectionClick();
                launchUrl(
                  Uri.https('www.google.com', '/maps/search/', {
                    'api': '1',
                    'query': '${incident.lat},${incident.lng}',
                  }),
                  mode: LaunchMode.externalApplication,
                );
              },
              icon: const Icon(Icons.map_rounded, size: 18),
              label: const Text(
                'Open in Maps',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              style: OutlinedButton.styleFrom(
                foregroundColor: palette.discIcon,
                side: BorderSide(color: palette.discIcon),
                minimumSize: const Size(double.infinity, 46),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ── Photos ───────────────────────────────────────────────────────────────────

class _MediaStrip extends StatelessWidget {
  const _MediaStrip({required this.urls});

  final List<String> urls;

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
    final palette = HomePalette.of(context);
    Widget placeholder() => Container(
      width: 160,
      height: 120,
      color: palette.surface,
      child: Icon(Icons.broken_image_rounded, color: palette.inkSoft),
    );

    return SizedBox(
      height: 120,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: urls.length,
        separatorBuilder: (_, _) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final url = urls[index];
          return GestureDetector(
            onTap: () => _showEnlargedImage(context, url),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: _isNetworkUrl(url)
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
                          color: palette.surface,
                          child: const Center(
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                        );
                      },
                      errorBuilder: (_, _, _) => placeholder(),
                    )
                  : Image.file(
                      File(url),
                      width: 160,
                      height: 120,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => placeholder(),
                    ),
            ),
          );
        },
      ),
    );
  }
}

// ── Progress timeline ────────────────────────────────────────────────────────

class _Step {
  const _Step(this.label, this.time, this.icon);

  final String label;

  /// Null for a step that has not happened yet.
  final DateTime? time;
  final IconData icon;
}

class _Timeline extends StatelessWidget {
  const _Timeline({required this.steps});

  final List<_Step> steps;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final lastDone = steps.lastIndexWhere((s) => s.time != null);

    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 32,
                  child: Column(
                    children: [
                      _dot(palette, steps[i], current: i == lastDone),
                      if (i < steps.length - 1)
                        Expanded(
                          child: Container(
                            width: 2,
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            color: i < lastDone
                                ? AppColors.successGreen
                                : palette.border,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: EdgeInsets.only(
                      top: 5,
                      bottom: i < steps.length - 1 ? 18 : 0,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          steps[i].label,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: i == lastDone
                                ? FontWeight.w800
                                : FontWeight.w600,
                            color: steps[i].time == null
                                ? palette.inkSoft
                                : palette.ink,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          steps[i].time == null
                              ? 'Pending'
                              : DateFormat('d MMM · h:mm a')
                                    .format(steps[i].time!.myr),
                          style: TextStyle(
                            fontSize: 12,
                            color: palette.inkSoft,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _dot(HomePalette palette, _Step step, {required bool current}) {
    final done = step.time != null;
    final bg = !done
        ? palette.background
        : current
        ? palette.primary
        : AppColors.successGreen;
    return Container(
      width: 32,
      height: 32,
      decoration: BoxDecoration(
        color: bg,
        shape: BoxShape.circle,
        border: done ? null : Border.all(color: palette.border, width: 1.5),
      ),
      child: Icon(
        done && !current ? Icons.check_rounded : step.icon,
        size: 16,
        color: done ? Colors.white : palette.inkSoft,
      ),
    );
  }
}

// ── Building blocks ──────────────────────────────────────────────────────────

class _WhiteCard extends StatelessWidget {
  const _WhiteCard({required this.child, this.padding});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: HomePalette.of(context).surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: child,
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: HomePalette.of(context).ink,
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
    final palette = HomePalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: palette.disc,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.cloud_off_rounded,
                size: 32,
                color: palette.discIcon,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Couldn’t load this incident',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.w700,
                color: palette.ink,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              message,
              style: TextStyle(fontSize: 13, color: palette.inkSoft),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Try again'),
              style: FilledButton.styleFrom(
                backgroundColor: palette.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size(160, 48),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Loading placeholder shaped like the real page: hero, facts row, a text
/// card and the location card, pulsing gently.
class _DetailSkeleton extends StatelessWidget {
  const _DetailSkeleton();

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    Widget card({required Widget child}) => Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(20),
      ),
      child: child,
    );
    Widget fact() => const Expanded(
      child: Column(
        children: [
          SkeletonBox(height: 40, shape: BoxShape.circle),
          SizedBox(height: 10),
          SkeletonBox(width: 56, height: 14),
          SizedBox(height: 6),
          SkeletonBox(width: 70, height: 10),
        ],
      ),
    );

    return SkeletonShimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 40),
        children: [
          // Hero
          Container(
            height: 210,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(24),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    SkeletonBox(width: 54, height: 22, radius: 8),
                    SizedBox(width: 6),
                    SkeletonBox(width: 84, height: 22, radius: 8),
                  ],
                ),
                Spacer(),
                SkeletonBox(width: 90, height: 10),
                SizedBox(height: 10),
                SkeletonBox(height: 20),
                SizedBox(height: 8),
                SkeletonBox(width: 200, height: 20),
                SizedBox(height: 10),
                SkeletonBox(width: 150, height: 12),
              ],
            ),
          ),
          const SizedBox(height: 14),
          card(child: Row(children: [fact(), fact(), fact()])),
          const SizedBox(height: 22),
          const SkeletonBox(width: 130, height: 16),
          const SizedBox(height: 10),
          card(
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SkeletonBox(height: 12),
                SizedBox(height: 8),
                SkeletonBox(height: 12),
                SizedBox(height: 8),
                SkeletonBox(width: 180, height: 12),
              ],
            ),
          ),
          const SizedBox(height: 22),
          const SkeletonBox(width: 90, height: 16),
          const SizedBox(height: 10),
          card(
            child: const Row(
              children: [
                SkeletonBox(height: 40, shape: BoxShape.circle),
                SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SkeletonBox(height: 14),
                      SizedBox(height: 8),
                      SkeletonBox(width: 120, height: 10),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
