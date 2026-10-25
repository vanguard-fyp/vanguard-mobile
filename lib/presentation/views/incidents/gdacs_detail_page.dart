import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/app_tints.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/data/model/incidents/gdacs_event.dart';
import 'package:vanguard_mobile/data/service/weather/weather_service.dart';
import 'package:vanguard_mobile/presentation/widgets/home/hazard_art.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/snackbar_utility.dart';
import 'package:vanguard_mobile/core/utils/myr_time.dart';

/// Read-only detail view for a global GDACS disaster [event], laid out like
/// the local incident detail: artwork hero, key facts, about, location and
/// the GDACS source link.
class GdacsDetailPage extends StatelessWidget {
  const GdacsDetailPage({super.key, required this.event});

  final GdacsEvent event;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final hasLink = (event.link ?? '').isNotEmpty;

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(Icons.chevron_left, color: palette.ink),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          'Worldwide alert',
          style: TextStyle(
            color: palette.ink,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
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
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            _Hero(event: event),
            const SizedBox(height: 14),
            _FactsRow(event: event),
            const SizedBox(height: 22),
            const _SectionLabel('About this alert'),
            const SizedBox(height: 10),
            _WhiteCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // GDACS strength line, e.g. "Magnitude 5.4M, Depth 10km".
                  if ((event.severity ?? '').trim().isNotEmpty) ...[
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: palette.disc,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.speed_rounded,
                            size: 18,
                            color: palette.discIcon,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              event.severity!.trim(),
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: palette.ink,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                  Text(
                    event.description.trim().isEmpty
                        ? 'No further details are available for this alert.'
                        : event.description.trim(),
                    style: TextStyle(
                      fontSize: 14.5,
                      height: 1.55,
                      color: palette.ink,
                    ),
                  ),
                ],
              ),
            ),
            if (event.lat != 0 || event.lon != 0) ...[
              const SizedBox(height: 22),
              const _SectionLabel('Location'),
              const SizedBox(height: 10),
              _LocationCard(event: event),
            ],
            const SizedBox(height: 22),
            const _SectionLabel('Timeline'),
            const SizedBox(height: 10),
            _WhiteCard(child: _Timeline(steps: _timelineFor(event))),
            if (hasLink) ...[
              const SizedBox(height: 22),
              _SourceCard(onOpen: () => _openGdacs(context)),
            ],
          ],
        ),
      ),
    );
  }

  List<_Step> _timelineFor(GdacsEvent e) {
    final issued = e.dateAdded ?? e.date;
    final ongoing = e.isCurrent ?? e.toDate == null;
    final updated = e.dateModified;
    return [
      _Step('Alert issued by GDACS', issued, Icons.campaign_rounded),
      if (e.fromDate != null && e.fromDate != issued)
        _Step('Event started', e.fromDate, Icons.play_arrow_rounded),
      if (updated != null && updated != issued)
        _Step('Latest update', updated, Icons.update_rounded),
      if (ongoing)
        const _Step('Event ended', null, Icons.flag_rounded)
      else
        _Step('Event ended', e.toDate ?? updated ?? issued, Icons.flag_rounded),
    ];
  }

  Future<void> _openGdacs(BuildContext context) async {
    final link = event.link;
    if (link == null || link.isEmpty) return;
    HapticFeedback.selectionClick();
    final ok = await launchUrl(
      Uri.parse(link),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && context.mounted) {
      showCustomSnackbar(
        context,
        'Could not open the GDACS page.',
        isError: true,
      );
    }
  }
}

// ── Shared look ──────────────────────────────────────────────────────────────

/// GDACS colours mapped onto the app's tones.
AppTint _alertTint(BuildContext context, String? level) => switch (level
    ?.toLowerCase()
    .trim()) {
  'red' => AppTint(
    AppColors.criticalBrick.withValues(alpha: 0.12),
    AppColors.criticalBrick,
  ),
  'orange' => AppTint.of(context, AppTone.caution),
  'green' => AppTint.of(context, AppTone.aid),
  _ => AppTint(HomePalette.of(context).disc, HomePalette.of(context).discIcon),
};

String _alertLabel(String? level) {
  if (level == null || level.trim().isEmpty) return 'Advisory';
  final l = level.trim();
  return '${l[0].toUpperCase()}${l.substring(1).toLowerCase()} alert';
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.ink, required this.bg});

  final String label;
  final Color ink;
  final Color bg;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: ink),
      ),
    );
  }
}

// ── Hero ─────────────────────────────────────────────────────────────────────

class _Hero extends StatelessWidget {
  const _Hero({required this.event});

  final GdacsEvent event;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final tint = _alertTint(context, event.alertLevel);
    final countries = event.affectedCountries?.trim() ?? '';

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        height: 210,
        child: Stack(
          fit: StackFit.expand,
          children: [
            HazardArt(
              hazard: event.hazardName,
              icon: event.eventIcon,
              iconSize: 44,
              iconAlignment: Alignment.topRight,
              iconPadding: const EdgeInsets.all(18),
            ),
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
                  // Wrap, not Row, so long labels never overflow the hero.
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      _Pill(
                        label: _alertLabel(event.alertLevel),
                        ink: tint.ink,
                        bg: palette.surface,
                      ),
                      if (event.isCurrent ?? false)
                        _Pill(
                          label: 'Ongoing',
                          ink: palette.discIcon,
                          bg: palette.surface,
                        ),
                    ],
                  ),
                  const Spacer(),
                  Text(
                    event.hazardName.toUpperCase(),
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.75),
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    event.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 19,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                    ),
                  ),
                  if (countries.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Icon(
                          Icons.flag_rounded,
                          size: 14,
                          color: Colors.white.withValues(alpha: 0.8),
                        ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: Text(
                            countries,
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
  const _FactsRow({required this.event});

  final GdacsEvent event;

  String _duration() {
    final from = event.fromDate;
    // Ongoing events count up to today.
    final to =
        event.toDate ?? ((event.isCurrent ?? false) ? DateTime.now() : null);
    if (from != null && to != null) {
      final days = to.difference(from).inDays + 1;
      return days <= 1 ? '1 day' : '$days days';
    }
    final weeks = event.durationInWeek;
    if (weeks != null && weeks > 0) {
      return weeks == 1 ? '1 week' : '$weeks weeks';
    }
    return '—';
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final updated = event.dateModified ?? event.date;

    Widget fact(IconData icon, String value, String label) => Expanded(
      child: Column(
        children: [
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
          Text(label, style: TextStyle(fontSize: 11.5, color: palette.inkSoft)),
        ],
      ),
    );
    Widget divider() => Container(width: 1, height: 52, color: palette.border);

    return _WhiteCard(
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 8),
      child: Row(
        children: [
          fact(
            Icons.event_rounded,
            DateFormat('d MMM').format((event.fromDate ?? event.date).myr),
            'Started',
          ),
          divider(),
          fact(Icons.timelapse_rounded, _duration(), 'Duration'),
          divider(),
          fact(
            Icons.update_rounded,
            DateFormat('d MMM').format(updated.myr),
            'Last update',
          ),
        ],
      ),
    );
  }
}

// ── Location ─────────────────────────────────────────────────────────────────

class _LocationCard extends StatelessWidget {
  const _LocationCard({required this.event});

  final GdacsEvent event;

  /// Reverse-geocoded place name; empty when the lookup fails (offshore
  /// quakes and cyclones often have no nearby town).
  Future<String> _nearestPlace() async {
    try {
      final name = await WeatherService().getCityName(event.lat, event.lon);
      return name == 'Unknown' ? '' : name;
    } catch (_) {
      return '';
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final countries = event.affectedCountries?.trim() ?? '';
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
                  Icons.public_rounded,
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
                      countries.isEmpty ? 'Affected area' : countries,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: palette.ink,
                      ),
                    ),
                    FutureBuilder<String>(
                      future: _nearestPlace(),
                      builder: (context, snap) {
                        final near = snap.data ?? '';
                        if (near.isEmpty) return const SizedBox.shrink();
                        return Padding(
                          padding: const EdgeInsets.only(top: 3),
                          child: Text(
                            'Near $near',
                            style: TextStyle(
                              fontSize: 13,
                              height: 1.35,
                              color: palette.ink,
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${event.lat.toStringAsFixed(4)}, '
                      '${event.lon.toStringAsFixed(4)}',
                      style: TextStyle(
                        fontSize: 12,
                        color: palette.inkSoft,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: () {
              HapticFeedback.selectionClick();
              launchUrl(
                Uri.https('www.google.com', '/maps/search/', {
                  'api': '1',
                  'query': '${event.lat},${event.lon}',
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
      ),
    );
  }
}

// ── Source ───────────────────────────────────────────────────────────────────

class _SourceCard extends StatelessWidget {
  const _SourceCard({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onOpen,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: palette.disc,
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.verified_rounded,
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
                      'Source: GDACS',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: palette.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Global Disaster Alert and Coordination System. '
                      'Open the full report.',
                      style: TextStyle(fontSize: 12.5, color: palette.inkSoft),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.open_in_new_rounded,
                size: 20,
                color: palette.discIcon,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Timeline ─────────────────────────────────────────────────────────────────

class _Step {
  const _Step(this.label, this.time, this.icon);

  final String label;

  /// Null for a step that has not happened yet.
  final DateTime? time;
  final IconData icon;
}

/// Same vertical stepper as the local incident detail's "Progress".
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
                              ? 'Still ongoing'
                              : DateFormat('d MMM yyyy · h:mm a')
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
