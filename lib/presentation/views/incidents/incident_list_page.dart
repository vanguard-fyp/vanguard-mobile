
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import 'package:vanguard_mobile/data/model/incidents/incident_feed_item.dart';
import 'package:vanguard_mobile/domain/incidents/incident_feed_cubit.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/incident_feed_card.dart';
import 'package:vanguard_mobile/presentation/widgets/skeleton/incident_card_skeleton.dart';

/// Route args for [IncidentListPage].
///
/// [scope] — 'local' | 'global'; determines which feed tab to start on.
/// [initialSection] — 'active' | 'monitored'; the section to land in.
class IncidentListArgs {
  const IncidentListArgs({this.scope = 'local', this.initialSection = 'active'});
  final String scope;
  final String initialSection;
}

/// Full-screen paginated list of incidents for a given scope and section.
///
/// Shows two tabs — **Active & Critical** and **Monitored** — each loading 10
/// items initially, then 10 more each time the user scrolls to the bottom.
class IncidentListPage extends StatefulWidget {
  const IncidentListPage({
    super.key,
    this.scope = 'local',
    this.initialSection = 'active',
  });

  final String scope;
  final String initialSection;

  @override
  State<IncidentListPage> createState() => _IncidentListPageState();
}

class _IncidentListPageState extends State<IncidentListPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    final startIndex = widget.initialSection == 'monitored' ? 1 : 0;
    _tabController = TabController(length: 2, vsync: this, initialIndex: startIndex);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _openItem(IncidentFeedItem item) {
    HapticFeedback.selectionClick();
    switch (item) {
      case LocalFeedItem(:final incident):
        context.push('/incidents/${incident.id}');
      case GlobalFeedItem(:final event):
        final id = Uri.encodeComponent(event.eventId ?? event.title);
        context.push('/gdacs/$id', extra: event);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final isLocal = widget.scope == 'local';

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        elevation: 0,
        title: Text(
          isLocal ? 'Local Incidents' : 'Global Alerts (GDACS)',
          style: TextStyle(fontWeight: FontWeight.w800, color: palette.ink),
        ),
        leading: GestureDetector(
          onTap: () => Navigator.pop(context),
          child: Icon(Icons.chevron_left, color: palette.ink),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Container(
              height: 40,
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: palette.border),
              ),
              child: TabBar(
                controller: _tabController,
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                indicator: BoxDecoration(
                  color: palette.accent,
                  borderRadius: BorderRadius.circular(10),
                ),
                labelColor: Colors.white,
                unselectedLabelColor: palette.inkSoft,
                labelStyle: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                ),
                tabs: const [
                  Tab(text: 'Active & Critical'),
                  Tab(text: 'Monitored'),
                ],
              ),
            ),
          ),
        ),
      ),
      body: BlocBuilder<IncidentFeedCubit, IncidentFeedState>(
        builder: (context, state) {
          final cubit = context.read<IncidentFeedCubit>();
          final allItems = isLocal
              ? cubit.localView()
              : cubit.globalView();

          final activeItems = allItems.where(_isActive).toList();
          final monitoredItems = allItems.where((i) => !_isActive(i)).toList();

          return TabBarView(
            controller: _tabController,
            children: [
              _PaginatedSection(
                key: const ValueKey('active'),
                items: activeItems,
                isLoading: state.isLoading && allItems.isEmpty,
                emptyMessage: isLocal
                    ? 'No active or critical local incidents right now.'
                    : 'No red / orange GDACS alerts at this time.',
                onTap: _openItem,
              ),
              _PaginatedSection(
                key: const ValueKey('monitored'),
                items: monitoredItems,
                isLoading: state.isLoading && allItems.isEmpty,
                emptyMessage: isLocal
                    ? 'No monitored incidents in this region.'
                    : 'No green-level GDACS events.',
                onTap: _openItem,
              ),
            ],
          );
        },
      ),
    );
  }

  static bool _isActive(IncidentFeedItem item) {
    if (item is LocalFeedItem) {
      final sev = item.incident.severity.toLowerCase();
      final stat = item.incident.status.toLowerCase();
      return sev == 'critical' || sev == 'high' || stat == 'active' || stat == 'responding';
    }
    if (item is GlobalFeedItem) {
      final alert = item.event.alertLevel?.toLowerCase();
      return alert == 'red' || alert == 'orange';
    }
    return false;
  }
}

// ─── Paginated section (10 + scroll for 10 more) ─────────────────────────────

class _PaginatedSection extends StatefulWidget {
  const _PaginatedSection({
    super.key,
    required this.items,
    required this.isLoading,
    required this.emptyMessage,
    required this.onTap,
  });

  final List<IncidentFeedItem> items;
  final bool isLoading;
  final String emptyMessage;
  final void Function(IncidentFeedItem) onTap;

  @override
  State<_PaginatedSection> createState() => _PaginatedSectionState();
}

class _PaginatedSectionState extends State<_PaginatedSection>
    with AutomaticKeepAliveClientMixin {
  static const _pageSize = 10;
  int _visibleCount = _pageSize;
  late final ScrollController _scroll;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _scroll = ScrollController()..addListener(_onScroll);
  }

  @override
  void didUpdateWidget(_PaginatedSection old) {
    super.didUpdateWidget(old);
    // Reset window when underlying item list changes (e.g. after a refresh).
    if (old.items.length != widget.items.length) {
      _visibleCount = _pageSize;
    }
  }

  void _onScroll() {
    if (_scroll.position.pixels >= _scroll.position.maxScrollExtent - 300) {
      if (_visibleCount < widget.items.length) {
        setState(() => _visibleCount = (_visibleCount + _pageSize)
            .clamp(0, widget.items.length + _pageSize));
      }
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final palette = HomePalette.of(context);

    if (widget.isLoading) {
      return const IncidentListSkeleton(
        padding: EdgeInsets.fromLTRB(16, 12, 16, 24),
      );
    }

    if (widget.items.isEmpty) {
      return _EmptySection(message: widget.emptyMessage);
    }

    final visible = widget.items.take(_visibleCount).toList();
    final hasMore = _visibleCount < widget.items.length;

    return ListView.separated(
      controller: _scroll,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
      itemCount: visible.length + 1, // +1 for loader / end marker
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        if (index == visible.length) {
          return hasMore
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 20),
                  child: Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.4),
                    ),
                  ),
                )
              : Padding(
                  padding: const EdgeInsets.symmetric(vertical: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Container(
                        width: 40,
                        height: 1.5,
                        color: palette.border,
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Icon(
                          Icons.check_circle_outline_rounded,
                          size: 15,
                          color: palette.inkSoft,
                        ),
                      ),
                      Container(
                        width: 40,
                        height: 1.5,
                        color: palette.border,
                      ),
                    ],
                  ),
                );
        }
        final item = visible[index];
        return IncidentFeedCard(
          item: item,
          onTap: () => widget.onTap(item),
        );
      },
    );
  }
}

// ─── Empty state ─────────────────────────────────────────────────────────────

class _EmptySection extends StatelessWidget {
  const _EmptySection({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.inbox_rounded, size: 52, color: palette.inkSoft),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: palette.inkSoft,
                height: 1.4,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
