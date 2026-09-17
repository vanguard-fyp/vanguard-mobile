import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_fonts/google_fonts.dart';

import 'package:vanguard_mobile/core/theme/severity_colors.dart';
import 'package:vanguard_mobile/data/model/announcement/announcement.dart';
import 'package:vanguard_mobile/domain/announcement/announcement_cubit.dart';

/// A gently auto-scrolling strip of active announcements.
///
/// Reads [AnnouncementCubit] state and cycles through announcement cards every
/// few seconds. When there is nothing to show, a friendly, muted placeholder
/// reassures the user rather than leaving an empty gap.
class AnnouncementStrip extends StatefulWidget {
  const AnnouncementStrip({super.key});

  @override
  State<AnnouncementStrip> createState() => _AnnouncementStripState();
}

class _AnnouncementStripState extends State<AnnouncementStrip> {
  static const double _height = 110;
  final PageController _pageController = PageController();
  Timer? _timer;
  int _page = 0;
  int _count = 0;

  @override
  void dispose() {
    _timer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _syncAutoScroll(int count) {
    _count = count;
    if (count <= 1) {
      _timer?.cancel();
      _timer = null;
      return;
    }
    _timer ??= Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !_pageController.hasClients || _count <= 1) return;
      _page = (_page + 1) % _count;
      _pageController.animateToPage(
        _page,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeInOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AnnouncementCubit>().state;
    final items = state.announcements;

    // Keep the auto-scroll timer aligned with the current item count.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _syncAutoScroll(items.length);
    });

    if (items.isEmpty) {
      return const SizedBox(height: _height, child: _EmptyAnnouncementCard());
    }

    return SizedBox(
      height: _height,
      child: PageView.builder(
        controller: _pageController,
        itemCount: items.length,
        onPageChanged: (i) => _page = i,
        itemBuilder: (context, index) =>
            _AnnouncementCard(announcement: items[index]),
      ),
    );
  }
}

// ─── Announcement card ──────────────────────────────────────────────────────

class _AnnouncementCard extends StatelessWidget {
  const _AnnouncementCard({required this.announcement});

  final Announcement announcement;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final accent = severityColor(context, announcement.severity);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 2),
      padding: const EdgeInsets.fromLTRB(0, 14, 16, 14),
      decoration: BoxDecoration(
        color: cs.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border(left: BorderSide(color: accent, width: 5)),
        boxShadow: [
          BoxShadow(
            color: cs.onSurface.withValues(alpha: 0.06),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  announcement.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.inter(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(height: 8),
                _CategoryChip(
                  label: announcement.category,
                  accent: accent,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CategoryChip extends StatelessWidget {
  const _CategoryChip({required this.label, required this.accent});

  final String label;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final display = label.trim().isEmpty ? 'Notice' : label;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        display,
        style: GoogleFonts.inter(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
          color: accent,
        ),
      ),
    );
  }
}

// ─── Empty state ────────────────────────────────────────────────────────────

class _EmptyAnnouncementCard extends StatelessWidget {
  const _EmptyAnnouncementCard();

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 18),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Row(
        children: [
          Icon(
            Icons.spa_rounded,
            color: cs.onSurfaceVariant,
            size: 22,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'No active announcements — stay safe.',
              style: GoogleFonts.inter(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
