import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:vanguard_mobile/core/theme/severity_colors.dart';
import 'package:vanguard_mobile/data/model/incidents/gdacs_event.dart';

/// A prominent (but not garish) banner surfacing the single most severe
/// nearby GDACS alert. Only renders when a red or orange local alert exists.
///
/// Slides down and fades in on appearance, and can be dismissed by the user.
class AlertBanner extends StatefulWidget {
  const AlertBanner({super.key, required this.localAlerts, this.userPosition});

  final List<GdacsEvent> localAlerts;
  final Position? userPosition;

  @override
  State<AlertBanner> createState() => _AlertBannerState();
}

class _AlertBannerState extends State<AlertBanner>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<Offset> _slide;
  late final Animation<double> _fade;
  bool _dismissed = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _slide = Tween<Offset>(
      begin: const Offset(0, -0.25),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic));
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  /// Priority order: red before orange, then most recent first.
  GdacsEvent? _topAlert() {
    final severe = widget.localAlerts.where((e) {
      final l = e.alertLevel?.toLowerCase().trim();
      return l == 'red' || l == 'orange';
    }).toList();
    if (severe.isEmpty) return null;
    severe.sort((a, b) {
      final ra = a.alertLevel?.toLowerCase().trim() == 'red' ? 0 : 1;
      final rb = b.alertLevel?.toLowerCase().trim() == 'red' ? 0 : 1;
      if (ra != rb) return ra.compareTo(rb);
      return b.date.compareTo(a.date);
    });
    return severe.first;
  }

  String? _distanceLabel(GdacsEvent event) {
    final pos = widget.userPosition;
    if (pos == null) return null;
    final metres = Geolocator.distanceBetween(
      pos.latitude,
      pos.longitude,
      event.lat,
      event.lon,
    );
    final km = metres / 1000;
    if (km < 1) return '${metres.round()} m away';
    return '${km.toStringAsFixed(km < 10 ? 1 : 0)} km away';
  }

  @override
  Widget build(BuildContext context) {
    if (_dismissed) return const SizedBox.shrink();
    final event = _topAlert();
    if (event == null) return const SizedBox.shrink();

    final cs = Theme.of(context).colorScheme;
    final accent = alertLevelColor(context, event.alertLevel);
    final distance = _distanceLabel(event);

    return SlideTransition(
      position: _slide,
      child: FadeTransition(
        opacity: _fade,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: accent.withValues(alpha: 0.55)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.18),
                  shape: BoxShape.circle,
                ),
                child: Icon(event.eventIcon, color: accent, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        _LevelBadge(
                          label: (event.alertLevel ?? 'Alert').toUpperCase(),
                          accent: accent,
                        ),
                        if (distance != null) ...[
                          const SizedBox(width: 8),
                          Flexible(
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.near_me_rounded,
                                  size: 13,
                                  color: cs.onSurfaceVariant,
                                ),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(
                                    distance,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.inter(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      event.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.inter(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        color: cs.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              IconButton(
                onPressed: () => setState(() => _dismissed = true),
                visualDensity: VisualDensity.compact,
                tooltip: 'Dismiss',
                icon: Icon(
                  Icons.close_rounded,
                  size: 20,
                  color: cs.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _LevelBadge extends StatelessWidget {
  const _LevelBadge({required this.label, required this.accent});

  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: accent,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: GoogleFonts.inter(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.4,
          color: accent.computeLuminance() > 0.5
              ? Theme.of(context).colorScheme.onSurface
              : Theme.of(context).colorScheme.onError,
        ),
      ),
    );
  }
}
