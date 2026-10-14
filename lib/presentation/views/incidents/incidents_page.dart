import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';

import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/data/model/incidents/incident_feed_item.dart';
import 'package:vanguard_mobile/domain/incidents/incident_feed_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/insight_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/my_reports_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/incident_feed_card.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/insight_card.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/my_report_card.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/sheets/incident_reporter_sheet.dart';
import 'package:vanguard_mobile/presentation/widgets/skeleton/incident_card_skeleton.dart';

/// Clean, unified Incidents hub with a 3-way segmented scope:
/// [ Local (Malaysia) ] | [ Global (GDACS) ] | [ My Reports ].
class IncidentsPage extends StatefulWidget {
  const IncidentsPage({super.key});

  @override
  State<IncidentsPage> createState() => _IncidentsPageState();
}

class _IncidentsPageState extends State<IncidentsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  Position? _position;
  bool _fabExtended = true;
  Timer? _fabTimer;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(_onTabChanged);
    _startFabTimer();
    WidgetsBinding.instance.addPostFrameCallback((_) => _initialLoad());
  }

  void _startFabTimer() {
    _fabTimer?.cancel();
    _fabTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _fabExtended = false);
    });
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) {
      setState(() => _fabExtended = true);
      _startFabTimer();
    }
  }

  @override
  void dispose() {
    _fabTimer?.cancel();
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  String _reporterContact() {
    final user = context.read<AuthCubit>().state.user;
    final phone = user?.phone?.trim();
    if (phone != null && phone.isNotEmpty) return phone;
    return user?.email ?? 'anonymous';
  }

  /// A fresh GPS fix, capped so a slow fix (indoors, emulator) never holds up
  /// the page. Null when location is off or no fix arrives in time.
  Future<Position?> _bestEffortPosition() async {
    try {
      return await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 8),
        ),
      );
    } catch (_) {
      return null;
    }
  }

  Future<Position?> _lastKnownPosition() async {
    try {
      return await Geolocator.getLastKnownPosition();
    } catch (_) {
      return null;
    }
  }

  /// Loads everything straight away with the last known position (instant),
  /// then refines distance ordering and the local insight once a fresh fix
  /// arrives, instead of waiting for GPS before fetching anything.
  Future<void> _initialLoad() async {
    final last = await _lastKnownPosition();
    if (!mounted) return;
    _position = last;
    final feed = context.read<IncidentFeedCubit>();
    final insights = context.read<InsightCubit>();
    final feedLoad = feed.loadFeed(last);
    context.read<MyReportsCubit>().loadMyReports(_reporterContact());
    insights.loadGlobal();

    final fresh = await _bestEffortPosition();
    if (!mounted) return;
    final pos = fresh ?? last;
    _position = pos;
    insights.loadLocal(lat: pos?.latitude, lng: pos?.longitude);
    // Re-sort only when the fresh fix is new information (no earlier fix, or
    // the user has moved more than 200 m since it).
    final moved =
        fresh != null &&
        (last == null ||
            Geolocator.distanceBetween(
                  last.latitude,
                  last.longitude,
                  fresh.latitude,
                  fresh.longitude,
                ) >
                200);
    if (moved) {
      await feedLoad;
      feed.updatePosition(fresh);
    }
  }

  Future<void> _refreshFeed() async {
    final pos = await _bestEffortPosition() ?? _position;
    if (!mounted) return;
    _position = pos;
    await context.read<IncidentFeedCubit>().loadFeed(pos);
    if (!mounted) return;
    context.read<InsightCubit>().loadLocal(
      lat: pos?.latitude,
      lng: pos?.longitude,
    );
  }

  Future<void> _refreshGlobal() async {
    await context.read<IncidentFeedCubit>().loadFeed(_position);
    if (!mounted) return;
    context.read<InsightCubit>().loadGlobal();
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

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        elevation: 0,
        title: Text(
          'Incident Operations',
          style: TextStyle(fontWeight: FontWeight.w800, color: palette.ink),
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
                  Tab(text: 'Local'),
                  Tab(text: 'Global GDACS'),
                  Tab(text: 'My Reports'),
                ],
              ),
            ),
          ),
        ),
      ),
      body: SafeArea(
        child: TabBarView(
          controller: _tabController,
          children: [
            _ScopeView(
              scope: 'Local',
              onRefresh: _refreshFeed,
              onOpen: _openItem,
            ),
            _ScopeView(
              scope: 'Global',
              onRefresh: _refreshGlobal,
              onOpen: _openItem,
            ),
            _MyReportsTab(
              onOpen: (report) => context.push('/incidents/${report.id}'),
            ),
          ],
        ),
      ),
      floatingActionButton: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 106),
          // Report a disaster hazard — writes to the incidents table. Emergency
          // rescue/medical requests live in the SOS long-press sheet on Home.
          child: FloatingActionButton.extended(
            heroTag: 'incidents_report_fab',
            onPressed: () => IncidentReporterSheet.show(context),
            backgroundColor: palette.accent,
            foregroundColor: Colors.white,
            isExtended: _fabExtended,
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'Report Hazard',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            tooltip: 'Report a disaster hazard',
          ),
        ),
      ),
    );
  }
}

// ─── Scope View (Local / Global) ─────────────────────────────────────────────

class _ScopeView extends StatefulWidget {
  const _ScopeView({
    required this.scope,
    required this.onRefresh,
    required this.onOpen,
  });

  final String scope; // 'Local' | 'Global'
  final Future<void> Function() onRefresh;
  final void Function(IncidentFeedItem) onOpen;

  @override
  State<_ScopeView> createState() => _ScopeViewState();
}

class _ScopeViewState extends State<_ScopeView>
    with AutomaticKeepAliveClientMixin {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  String _query = '';
  String? _severity;
  String? _region;
  String? _disasterType;

  // ── Windowing / infinite-scroll state ──────────────────────────────────
  // We render a growing window over the (already-loaded) filtered list so the
  // list is virtualized via ListView.builder and feels like infinite scroll.
  static const _pageSize = 10;
  int _visibleCount = _pageSize;

  /// Collapses the trending chips + filter dropdowns behind a toggle so the
  /// top of the page stays light; only the search bar shows by default.
  bool _filtersExpanded = false;

  bool get _isLocal => widget.scope == 'Local';

  int get _activeFilterCount {
    var n = 0;
    if (_isLocal ? _region != null : _disasterType != null) n++;
    if (_severity != null) n++;
    return n;
  }

  /// Display label for a local severity filter
  static String _severityLevelLabel(String severity) {
    switch (severity) {
      case 'Critical':
        return 'Critical';
      case 'High':
        return 'High';
      case 'Medium':
        return 'Medium';
      case 'Low':
        return 'Low';
      default:
        return severity;
    }
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 400) {
      _revealMore();
    }
  }

  void _revealMore() {
    if (!mounted) return;
    setState(() => _visibleCount += _pageSize);
  }

  /// Reset the window whenever the filters/search change so we don't show a
  /// stale, over-large window against a freshly narrowed list.
  void _resetWindow() => _visibleCount = _pageSize;

  List<String> get _severities =>
      _isLocal ? const ['Critical', 'High', 'Medium', 'Low'] : const [];
  List<String> get _alertLevels =>
      _isLocal ? const [] : const ['Red', 'Orange', 'Green'];

  static const _malaysiaRegions = [
    'All Regions',
    'Johor',
    'Kedah',
    'Kelantan',
    'Kuala Lumpur',
    'Labuan',
    'Melaka',
    'Negeri Sembilan',
    'Pahang',
    'Penang',
    'Perak',
    'Perlis',
    'Putrajaya',
    'Sabah',
    'Sarawak',
    'Selangor',
    'Terengganu',
  ];

  static const _globalDisasterTypes = [
    'All Types',
    'Flood',
    'Earthquake',
    'Tropical Cyclone',
    'Wildfire',
    'Drought',
  ];

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final palette = HomePalette.of(context);

    return Column(
      children: [
        // Search row: the field + a filter toggle. Everything else (trending
        // chips + filter dropdowns) collapses behind the toggle so the top
        // stays uncluttered and only the essentials show first.
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  onChanged: (v) => setState(() {
                    _query = v;
                    _resetWindow();
                  }),
                  style: TextStyle(color: palette.ink),
                  decoration: InputDecoration(
                    hintText: _isLocal
                        ? 'Search incidents, flood, state…'
                        : 'Search global disasters…',
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close_rounded, size: 18),
                            onPressed: () {
                              _controller.clear();
                              setState(() {
                                _query = '';
                                _resetWindow();
                              });
                            },
                          ),
                    filled: true,
                    fillColor: palette.surface,
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 14,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: palette.border),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(color: palette.border),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _buildFilterToggle(palette),
            ],
          ),
        ),

        // Collapsible section: trending chips + filter dropdowns.
        if (_filtersExpanded)
          Column(
            children: [
              // Trending Search Hints (Interactive)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 4,
                ),
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.local_fire_department_rounded,
                            color: Theme.of(context).colorScheme.error,
                            size: 16,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Trending:',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: palette.inkSoft,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 8),
                      if (_isLocal) ...[
                        ..._buildLocalTrendingChips(context, palette),
                      ] else ...[
                        _buildTrendingHintChip(
                          'Monsoon Floods',
                          'Flood',
                          palette,
                        ),
                        const SizedBox(width: 6),
                        _buildTrendingHintChip(
                          'Tropical Cyclones',
                          'Cyclone',
                          palette,
                        ),
                        const SizedBox(width: 6),
                        _buildTrendingHintChip(
                          'Earthquakes',
                          'Earthquake',
                          palette,
                        ),
                        const SizedBox(width: 6),
                        _buildTrendingHintChip(
                          'Wildfires',
                          'Wildfire',
                          palette,
                        ),
                      ],
                    ],
                  ),
                ),
              ),

              // Dropdown Filters Row (Clean Dual Selectors)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                child: Row(
                  children: [
                    // Region / Disaster Type Dropdown
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color:
                                (_isLocal
                                    ? _region != null
                                    : _disasterType != null)
                                ? palette.accent
                                : palette.border,
                          ),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: _isLocal
                                ? (_region ?? 'All Regions')
                                : (_disasterType ?? 'All Types'),
                            isExpanded: true,
                            menuMaxHeight: 280,
                            borderRadius: BorderRadius.circular(14),
                            icon: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: palette.inkSoft,
                              size: 20,
                            ),
                            style: TextStyle(
                              color: palette.ink,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                            dropdownColor: palette.surface,
                            items:
                                (_isLocal
                                        ? _malaysiaRegions
                                        : _globalDisasterTypes)
                                    .map(
                                      (val) => DropdownMenuItem(
                                        value: val,
                                        child: Text(
                                          val,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    )
                                    .toList(),
                            onChanged: (val) {
                              setState(() {
                                if (_isLocal) {
                                  _region =
                                      (val == null || val == 'All Regions')
                                      ? null
                                      : val;
                                } else {
                                  _disasterType =
                                      (val == null || val == 'All Types')
                                      ? null
                                      : val;
                                }
                                _resetWindow();
                              });
                            },
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Severity / Alert Level Dropdown
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _severity != null
                                ? palette.accent
                                : palette.border,
                          ),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value:
                                _severity ??
                                (_isLocal ? 'All Severities' : 'All Alerts'),
                            isExpanded: true,
                            menuMaxHeight: 280,
                            borderRadius: BorderRadius.circular(14),
                            icon: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              color: palette.inkSoft,
                              size: 20,
                            ),
                            style: TextStyle(
                              color: palette.ink,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                            dropdownColor: palette.surface,
                            items: [
                              DropdownMenuItem(
                                value: _isLocal
                                    ? 'All Severities'
                                    : 'All Alerts',
                                child: Text(
                                  _isLocal ? 'All Severities' : 'All Alerts',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              ...(_isLocal ? _severities : _alertLevels).map(
                                (s) => DropdownMenuItem(
                                  value: s,
                                  child: Text(
                                    _isLocal ? _severityLevelLabel(s) : s,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ),
                            ],
                            onChanged: (val) {
                              setState(() {
                                _severity =
                                    (val == null || val.startsWith('All'))
                                    ? null
                                    : val;
                                _resetWindow();
                              });
                            },
                          ),
                        ),
                      ),
                    ),

                    if (_region != null ||
                        _disasterType != null ||
                        _severity != null) ...[
                      const SizedBox(width: 6),
                      IconButton(
                        tooltip: 'Reset Filters',
                        icon: const Icon(
                          Icons.filter_alt_off_rounded,
                          size: 20,
                        ),
                        onPressed: () {
                          setState(() {
                            _region = null;
                            _disasterType = null;
                            _severity = null;
                            _resetWindow();
                          });
                        },
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),

        const SizedBox(height: 2),
        Expanded(
          child: RefreshIndicator(
            onRefresh: widget.onRefresh,
            child: BlocBuilder<IncidentFeedCubit, IncidentFeedState>(
              builder: (context, state) => _buildBody(context, state, palette),
            ),
          ),
        ),
      ],
    );
  }

  /// Filter toggle button with an active-filter count badge.
  Widget _buildFilterToggle(HomePalette palette) {
    final active = _activeFilterCount;
    final highlighted = _filtersExpanded || active > 0;
    return Material(
      color: highlighted ? palette.accent : palette.surface,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _filtersExpanded = !_filtersExpanded),
        child: Container(
          height: 46,
          width: 52,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: highlighted ? palette.accent : palette.border,
            ),
          ),
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Icon(
                Icons.tune_rounded,
                size: 22,
                color: highlighted ? Colors.white : palette.inkSoft,
              ),
              if (active > 0)
                Positioned(
                  right: -8,
                  top: -6,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.error,
                      shape: BoxShape.circle,
                    ),
                    child: Text(
                      '$active',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 9,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// Trending chips derived from the actual top active local incidents
  /// (composite-scored), not a hardcoded list. Tapping searches that district.
  List<Widget> _buildLocalTrendingChips(
    BuildContext context,
    HomePalette palette,
  ) {
    final trending = context.read<IncidentFeedCubit>().trendingLocal(limit: 6);
    if (trending.isEmpty) {
      return [
        Text(
          'No active incidents right now.',
          style: TextStyle(fontSize: 11.5, color: palette.inkSoft),
        ),
      ];
    }
    final seen = <String>{};
    final chips = <Widget>[];
    for (final inc in trending) {
      // Prefer district, then state, then a short location label as the term.
      final term = (inc.district?.trim().isNotEmpty ?? false)
          ? inc.district!.trim()
          : (inc.state?.trim().isNotEmpty ?? false)
          ? inc.state!.trim()
          : inc.location.split(',').first.trim();
      if (term.isEmpty || !seen.add(term.toLowerCase())) continue;
      if (chips.isNotEmpty) chips.add(const SizedBox(width: 6));
      chips.add(_buildTrendingHintChip('$term ${inc.type}', term, palette));
    }
    return chips;
  }

  Widget _buildTrendingHintChip(
    String label,
    String queryTerm,
    HomePalette palette,
  ) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        _controller.text = queryTerm;
        setState(() {
          _query = queryTerm;
          _resetWindow();
        });
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: palette.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: palette.border),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: palette.ink,
          ),
        ),
      ),
    );
  }

  Widget _buildBody(
    BuildContext context,
    IncidentFeedState state,
    HomePalette palette,
  ) {
    if (state.isLoading &&
        state.localIncidents.isEmpty &&
        state.globalIncidents.isEmpty) {
      return const IncidentListSkeleton(
        padding: EdgeInsets.fromLTRB(16, 8, 16, 96),
      );
    }

    final cubit = context.read<IncidentFeedCubit>();
    final List<IncidentFeedItem> items = _isLocal
        ? cubit.localView(query: _query, severity: _severity, region: _region)
        : cubit.globalView(
            query: _query,
            severity: _severity,
            eventType: _disasterType,
          );

    final error = _isLocal ? state.localError : state.globalError;

    // Partition items into Active/High Priority and Monitored/Other.
    final activeItems = items.where((item) {
      if (item is LocalFeedItem) {
        final sev = item.incident.severity.toLowerCase();
        final stat = item.incident.status.toLowerCase();
        return sev == 'critical' ||
            sev == 'high' ||
            stat == 'active' ||
            stat == 'responding';
      }
      if (item is GlobalFeedItem) {
        final alert = item.event.alertLevel?.toLowerCase();
        return alert == 'red' || alert == 'orange';
      }
      return false;
    }).toList();

    final monitoredItems = items
        .where((item) => !activeItems.contains(item))
        .toList();

    if (error != null) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          _ErrorBanner(
            message: _isLocal
                ? 'Local feed offline. Pull to refresh.'
                : 'GDACS telemetry offline. Pull to refresh.',
          ),
        ],
      );
    }

    if (items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          if (_query.trim().isEmpty)
            _InsightSection(scope: widget.scope.toLowerCase()),
          _EmptyState(
            icon: Icons.inbox_rounded,
            message: _query.trim().isEmpty
                ? (_isLocal
                    ? 'No local incidents found in ${_region ?? 'selected filters'}.'
                    : 'No global hazards detected matching criteria.')
                : 'No results found matching "$_query".',
          ),
        ],
      );
    }

    // If query/filters are active, display matching results in a paginated list
    final hasActiveFilter = _query.trim().isNotEmpty || _severity != null || (_isLocal ? _region != null : _disasterType != null);
    if (hasActiveFilter) {
      return ListView.separated(
        controller: _scrollController,
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        itemCount: items.take(_visibleCount).length + 1,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (context, index) {
          final visibleItems = items.take(_visibleCount).toList();
          if (index == visibleItems.length) {
            return _visibleCount < items.length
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
                : _EndOfListMarker(palette: palette);
          }
          final item = visibleItems[index];
          return IncidentFeedCard(
            item: item,
            onTap: () => widget.onOpen(item),
          );
        },
      );
    }

    // Vertical List Tile Feed Mode with Clean Section Headers
    return ListView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      children: [
        if (_query.trim().isEmpty)
          _InsightSection(scope: widget.scope.toLowerCase()),

        if (activeItems.isNotEmpty) ...[
          _buildSectionHeader(
            title: 'Active & Critical',
            icon: Icons.priority_high_rounded,
            count: activeItems.length,
            palette: palette,
          ),
          const SizedBox(height: 8),
          for (final item in activeItems.take(_visibleCount))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: IncidentFeedCard(
                item: item,
                onTap: () => widget.onOpen(item),
              ),
            ),
          const SizedBox(height: 12),
        ],

        if (monitoredItems.isNotEmpty) ...[
          _buildSectionHeader(
            title: 'Monitored',
            icon: Icons.shield_outlined,
            count: monitoredItems.length,
            palette: palette,
          ),
          const SizedBox(height: 8),
          for (final item in monitoredItems.take(_visibleCount))
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: IncidentFeedCard(
                item: item,
                onTap: () => widget.onOpen(item),
              ),
            ),
          const SizedBox(height: 12),
        ],

        if (_visibleCount < items.length)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 20),
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              ),
            ),
          )
        else
          _EndOfListMarker(palette: palette),
      ],
    );
  }

  Widget _buildSectionHeader({
    required String title,
    required IconData icon,
    required int count,
    required HomePalette palette,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Row(
        children: [
          Icon(icon, size: 16, color: palette.ink),
          const SizedBox(width: 6),
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: palette.ink,
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: palette.surfaceAlt,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: palette.border),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: palette.inkSoft,
              ),
            ),
          ),
        ],
      ),
    );
  }
}



/// The `____ * ____` end-of-list marker shown once every card is revealed.
class _EndOfListMarker extends StatelessWidget {
  const _EndOfListMarker({required this.palette});

  final HomePalette palette;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          _line(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Icon(
              Icons.check_circle_outline_rounded,
              size: 16,
              color: palette.inkSoft,
            ),
          ),
          _line(),
        ],
      ),
    );
  }

  Widget _line() {
    return Container(
      width: 48,
      height: 1.5,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [palette.border.withValues(alpha: 0), palette.border],
        ),
      ),
    );
  }
}

// ─── AI Insight Section ──────────────────────────────────────────────────────

class _InsightSection extends StatelessWidget {
  const _InsightSection({required this.scope});

  final String scope;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<InsightCubit, InsightState>(
      builder: (context, state) {
        final isLocal = scope == 'local';
        final insight = isLocal ? state.localInsight : state.globalInsight;
        final loading = isLocal ? state.isLoadingLocal : state.isLoadingGlobal;

        if (insight == null && !loading) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: InsightCard(insight: insight, isLoading: loading),
        );
      },
    );
  }
}

// ─── My Reports Tab ──────────────────────────────────────────────────────────

class _MyReportsTab extends StatelessWidget {
  const _MyReportsTab({required this.onOpen});

  final void Function(dynamic report) onOpen;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<MyReportsCubit, MyReportsState>(
      builder: (context, state) {
        if (state.isLoading && state.reports.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        if (state.reports.isEmpty) {
          return _EmptyReports();
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
          itemCount: state.reports.length,
          separatorBuilder: (context, index) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final report = state.reports[index];
            return MyReportCard(report: report, onTap: () => onOpen(report));
          },
        );
      },
    );
  }
}

class _EmptyReports extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.assignment_outlined, size: 56, color: palette.inkSoft),
            const SizedBox(height: 16),
            Text(
              'No Reports Submitted',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: palette.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Your citizen hazard submissions and status updates will appear here in real-time.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                color: palette.inkSoft,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Helpers ─────────────────────────────────────────────────────────────────

class _ErrorBanner extends StatelessWidget {
  const _ErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final critical = Theme.of(context).colorScheme.error;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: critical.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: critical.withValues(alpha: 0.22)),
      ),
      child: Row(
        children: [
          Icon(Icons.cloud_off_rounded, size: 16, color: critical),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: critical,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 60),
      child: Column(
        children: [
          Icon(icon, size: 48, color: palette.inkSoft),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: palette.inkSoft,
            ),
          ),
        ],
      ),
    );
  }
}
