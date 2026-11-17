import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/data/model/announcement/announcement.dart';
import 'package:vanguard_mobile/domain/announcement/announcement_cubit.dart';
import 'package:vanguard_mobile/core/utils/myr_time.dart';
import 'package:vanguard_mobile/core/utils/ai_markdown.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/ai_text.dart';

enum _Filter { all, unread }

/// [AnnouncementCubit] owns notification state, including read status and undoable deletion.
class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key, this.focusId});

  final String? focusId;

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  late _Filter _filter = widget.focusId == null ? _Filter.unread : _Filter.all;

  @override
  void initState() {
    super.initState();
    final id = widget.focusId;
    if (id != null) {
      final cubit = context.read<AnnouncementCubit>();
      cubit.loadAnnouncements(silent: true).then((_) => cubit.markRead(id));
    }
  }

  static bool _urgent(Announcement a) {
    final s = a.severity.toLowerCase();
    return s == 'critical' || s == 'high';
  }

  List<Announcement> _apply(AnnouncementState state) {
    final items = state.visible;
    return switch (_filter) {
      _Filter.all => items,
      _Filter.unread => items.where((a) => !state.isRead(a)).toList(),
    };
  }

  static String _dayLabel(DateTime ts) {
    // Calendar days in Malaysia time, whatever the phone's timezone.
    final now = myrNow();
    ts = ts.myr;
    final diff = DateTime(
      now.year,
      now.month,
      now.day,
    ).difference(DateTime(ts.year, ts.month, ts.day)).inDays;
    if (diff <= 0) return 'Today';
    if (diff == 1) return 'Yesterday';
    return 'Earlier';
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Scaffold(
      backgroundColor: palette.surface,
      appBar: AppBar(
        backgroundColor: palette.surface,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Back',
          icon: const Icon(Icons.chevron_left),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Notifications',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          BlocBuilder<AnnouncementCubit, AnnouncementState>(
            buildWhen: (a, b) => a.unreadCount != b.unreadCount,
            builder: (context, state) => IconButton(
              tooltip: 'Mark all as read',
              onPressed: state.unreadCount == 0
                  ? null
                  : () {
                      HapticFeedback.selectionClick();
                      context.read<AnnouncementCubit>().markAllRead();
                    },
              icon: const Icon(Icons.done_all_rounded),
              color: palette.discIcon,
            ),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: BlocBuilder<AnnouncementCubit, AnnouncementState>(
        builder: (context, state) {
          if (state.isLoading && state.visible.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          final items = _apply(state);
          final groups = <String, List<Announcement>>{};
          for (final a in items) {
            groups.putIfAbsent(_dayLabel(a.timestamp), () => []).add(a);
          }

          return RefreshIndicator(
            onRefresh: () =>
                context.read<AnnouncementCubit>().loadAnnouncements(),
            child: ListView(
              padding: const EdgeInsets.only(bottom: 24),
              children: [
                _FilterChips(
                  value: _filter,
                  unread: state.unreadCount,
                  onChanged: (f) => setState(() => _filter = f),
                ),
                if (items.isEmpty)
                  _Empty(error: state.error, filtered: _filter != _Filter.all)
                else ...[
                  for (final entry in groups.entries) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
                      child: Text(
                        entry.key,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: palette.ink,
                        ),
                      ),
                    ),
                    for (var i = 0; i < entry.value.length; i++) ...[
                      if (i > 0)
                        Divider(
                          height: 1,
                          indent: 76,
                          endIndent: 20,
                          color: palette.border,
                        ),
                      _SwipeToDelete(
                        key: ValueKey(entry.value[i].id),
                        announcement: entry.value[i],
                        child: _NotificationRow(
                          announcement: entry.value[i],
                          read: state.isRead(entry.value[i]),
                          urgent: _urgent(entry.value[i]),
                          initiallyExpanded:
                              entry.value[i].id == widget.focusId,
                        ),
                      ),
                    ],
                  ],
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: Text(
                      'Swipe left on a notification to delete it',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: palette.inkSoft),
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _FilterChips extends StatelessWidget {
  const _FilterChips({
    required this.value,
    required this.unread,
    required this.onChanged,
  });

  final _Filter value;
  final int unread;
  final ValueChanged<_Filter> onChanged;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final labels = {
      _Filter.all: 'All',
      _Filter.unread: unread > 0 ? 'Unread ($unread)' : 'Unread',
    };
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
      child: Row(
        children: [
          for (final f in _Filter.values) ...[
            ChoiceChip(
              label: Text(labels[f]!),
              selected: value == f,
              showCheckmark: false,
              onSelected: (_) => onChanged(f),
              selectedColor: palette.disc,
              backgroundColor: palette.surface,
              side: BorderSide(
                color: value == f ? palette.disc : palette.border,
              ),
              labelStyle: TextStyle(
                fontWeight: FontWeight.w600,
                color: value == f ? palette.discIcon : palette.ink,
              ),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _SwipeToDelete extends StatelessWidget {
  const _SwipeToDelete({
    super.key,
    required this.announcement,
    required this.child,
  });

  final Announcement announcement;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<AnnouncementCubit>();
    return Dismissible(
      key: ValueKey('dismiss-${announcement.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        color: AppColors.criticalBrick.withValues(alpha: 0.12),
        child: const Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.delete_outline_rounded, color: AppColors.criticalBrick),
            SizedBox(width: 6),
            Text(
              'Delete',
              style: TextStyle(
                color: AppColors.criticalBrick,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      onDismissed: (_) {
        HapticFeedback.mediumImpact();
        cubit.dismiss(announcement.id);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: const Text('Notification deleted'),
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () => cubit.restore(announcement.id),
              ),
            ),
          );
      },
      child: child,
    );
  }
}

class _NotificationRow extends StatefulWidget {
  const _NotificationRow({
    required this.announcement,
    required this.read,
    required this.urgent,
    this.initiallyExpanded = false,
  });

  final Announcement announcement;
  final bool read;
  final bool urgent;
  final bool initiallyExpanded;

  @override
  State<_NotificationRow> createState() => _NotificationRowState();
}

class _NotificationRowState extends State<_NotificationRow> {
  late bool _expanded = widget.initiallyExpanded;

  // Agency names and codes that stay upper case when a shouted (ALL CAPS)
  // title is shown in title case.
  static const _keepUpper = {
    'NADMA',
    'APM',
    'JPS',
    'MET',
    'PDRM',
    'MERS',
    'JKM',
    'KL',
    'SK',
    'LRT',
    'MRT',
    'PLUS',
    'AI',
    'SOS',
  };
  static const _small = {
    'a',
    'an',
    'and',
    'at',
    'by',
    'due',
    'for',
    'from',
    'in',
    'of',
    'on',
    'or',
    'the',
    'to',
    'via',
    'with',
  };

  /// "RED ALERT: EVACUATION ORDER FOR KOTA BHARU" → "Red Alert: Evacuation
  /// Order for Kota Bharu". Normally-cased titles are left untouched.
  static String _readable(String title) {
    final letters = title.replaceAll(RegExp(r'[^A-Za-z]'), '');
    if (letters.length < 6 || letters != letters.toUpperCase()) return title;
    var startOfPhrase = true;
    return title
        .split(' ')
        .map((w) {
          final bare = w.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
          String out;
          if (_keepUpper.contains(bare) || RegExp(r'\d').hasMatch(w)) {
            out = w;
          } else {
            final lower = w.toLowerCase();
            final small = !startOfPhrase && _small.contains(bare.toLowerCase());
            out = small || lower.isEmpty
                ? lower
                : lower[0].toUpperCase() + lower.substring(1);
          }
          if (bare.isNotEmpty) startOfPhrase = w.endsWith(':');
          return out;
        })
        .join(' ');
  }

  IconData get _icon {
    if (widget.announcement.isAdvisory) return Icons.auto_awesome_outlined;
    final c = widget.announcement.category.toLowerCase();
    if (c.contains('evacuat')) return Icons.directions_run_rounded;
    if (c.contains('warning') || c.contains('alert')) {
      return Icons.warning_amber_rounded;
    }
    if (c.contains('advisory') || c.contains('travel')) {
      return Icons.info_outline_rounded;
    }
    return Icons.campaign_outlined;
  }

  String _time(DateTime ts) {
    final diff = DateTime.now().difference(ts);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m ago';
    if (diff.inHours < 24) return '${diff.inHours}h ago';
    return '${diff.inDays}d ago';
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final a = widget.announcement;
    final read = widget.read;

    return InkWell(
      onTap: () {
        setState(() => _expanded = !_expanded);
        if (!read) context.read<AnnouncementCubit>().markRead(a.id);
      },
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: palette.disc,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(_icon, color: palette.discIcon, size: 21),
                ),
                if (!read)
                  Positioned(
                    right: -1,
                    top: -1,
                    child: Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: widget.urgent
                            ? AppColors.criticalBrick
                            : palette.discIcon,
                        shape: BoxShape.circle,
                        border: Border.all(color: palette.surface, width: 2),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Text(
                          _readable(AiMarkdown.plain(a.title)),
                          style: TextStyle(
                            fontSize: 14.5,
                            height: 1.3,
                            fontWeight: read
                                ? FontWeight.w600
                                : FontWeight.w800,
                            color: palette.ink,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          _time(a.timestamp),
                          style: TextStyle(
                            fontSize: 12,
                            color: palette.inkSoft,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (a.isAdvisory || a.category.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (a.isAdvisory) ...[
                          const _AiBadge(),
                          const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: Text(
                            [
                              if (a.category.isNotEmpty) a.category,
                              if (a.isAdvisory) 'Not an official order',
                            ].join(' · '),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: widget.urgent
                                  ? AppColors.criticalBrick
                                  : palette.inkSoft,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 4),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 180),
                    alignment: Alignment.topCenter,
                    child: AiText(
                      a.content,
                      maxLines: _expanded ? null : 2,
                      overflow: _expanded
                          ? TextOverflow.visible
                          : TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        height: 1.45,
                        color: palette.inkSoft,
                      ),
                    ),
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

/// Marks a notification written by the AI early-warning model.
class _AiBadge extends StatelessWidget {
  const _AiBadge();

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Semantics(
      label: 'From AI',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
        decoration: BoxDecoration(
          color: palette.disc,
          borderRadius: BorderRadius.circular(5),
        ),
        child: ExcludeSemantics(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.auto_awesome, size: 10, color: palette.discIcon),
              const SizedBox(width: 3),
              Text(
                'AI',
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800,
                  color: palette.discIcon,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty({this.error, this.filtered = false});

  final String? error;
  final bool filtered;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final title = error != null
        ? 'Couldn\'t load notifications'
        : filtered
        ? 'Nothing here'
        : 'You\'re all caught up';
    final body = error != null
        ? 'Pull down to try again.'
        : filtered
        ? 'You have no unread notifications.'
        : 'Alerts and advisories for your area will appear here.';
    return Padding(
      padding: const EdgeInsets.fromLTRB(32, 80, 32, 32),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              color: palette.disc,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.notifications_none_rounded,
              size: 30,
              color: palette.discIcon,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: palette.ink,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: palette.inkSoft),
          ),
        ],
      ),
    );
  }
}
