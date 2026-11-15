import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';

import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/data/model/incidents/incident_feed_item.dart';
import 'package:vanguard_mobile/domain/incidents/incident_feed_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/insight_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/predictions_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/incidents/prediction_strip.dart';
import 'package:vanguard_mobile/domain/incidents/my_reports_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/incident_feed_card.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/insight_card.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/insight_mascot.dart';
import 'package:vanguard_mobile/data/model/incidents/incident_insight.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/my_report_card.dart';
import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/app_tints.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/sheets/incident_reporter_sheet.dart';
import 'package:vanguard_mobile/presentation/widgets/skeleton/incident_card_skeleton.dart';

/// Most the Trending panel under the search box may take: what is left after
/// the search row, spacing and filter chips, and never more than half the
/// space. With the keyboard open that can be small, so the panel scrolls.
@visibleForTesting
double trendingPanelMaxHeight({
  required double available,
  required double textScale,
  required bool hasFilterChips,
}) {
  if (!available.isFinite) return 320;
  final reserved = 10 + 56 * textScale + 18 + (hasFilterChips ? 46 : 0);
  return math.max(0, math.min(available * 0.5, available - reserved));
}

/// Incidents hub: a two-way scope [ Malaysia | Worldwide ], with the user's
/// own reports one tap away in the app bar.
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
    _tabController = TabController(length: 2, vsync: this);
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
    final predictions = context.read<PredictionsCubit>()
      ..load(lat: last?.latitude, lng: last?.longitude);

    final fresh = await _bestEffortPosition();
    if (!mounted) return;
    final pos = fresh ?? last;
    _position = pos;
    insights.loadLocal(lat: pos?.latitude, lng: pos?.longitude);
    if (fresh != null) {
      predictions.load(lat: fresh.latitude, lng: fresh.longitude);
    }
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
    context.read<PredictionsCubit>().load(
      lat: pos?.latitude,
      lng: pos?.longitude,
    );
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

  void _openMyReports() {
    HapticFeedback.selectionClick();
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(
        builder: (_) => _MyReportsPage(
          onOpen: (report) => context.push('/incidents/${report.id}'),
        ),
      ),
    );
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
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Incidents',
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.w800,
            color: palette.ink,
          ),
        ),
        actions: [
          BlocBuilder<MyReportsCubit, MyReportsState>(
            buildWhen: (a, b) => a.reports.length != b.reports.length,
            builder: (context, state) => Padding(
              padding: const EdgeInsets.only(right: 12),
              child: TextButton.icon(
                onPressed: _openMyReports,
                icon: const Icon(Icons.assignment_rounded, size: 18),
                label: Text(
                  state.reports.isEmpty
                      ? 'My reports'
                      : 'My reports (${state.reports.length})',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                style: TextButton.styleFrom(
                  foregroundColor: palette.discIcon,
                  backgroundColor: palette.disc,
                  shape: const StadiumBorder(),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                ),
              ),
            ),
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(50),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 4),
            child: Container(
              height: 42,
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(21),
              ),
              child: TabBar(
                controller: _tabController,
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                indicator: BoxDecoration(
                  color: palette.primary,
                  borderRadius: BorderRadius.circular(17),
                ),
                labelColor: Colors.white,
                unselectedLabelColor: palette.inkSoft,
                labelStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                ),
                tabs: const [
                  Tab(text: 'Malaysia'),
                  Tab(text: 'Worldwide'),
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
          ],
        ),
      ),
      floatingActionButton: SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 106),
          // Report a disaster hazard
          child: _ReportButton(
            extended: _fabExtended,
            onPressed: () => IncidentReporterSheet.show(context),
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
  final _focus = FocusNode();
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

  bool get _isLocal => widget.scope == 'Local';

  int get _activeFilterCount {
    var n = 0;
    if (_isLocal ? _region != null : _disasterType != null) n++;
    if (_severity != null) n++;
    return n;
  }

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    _focus.addListener(() => setState(() {}));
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
    'Volcano',
    'Tsunami',
  ];

  @override
  bool get wantKeepAlive => true;

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _setQuery(String q) => setState(() {
    _query = q;
    _resetWindow();
  });

  void _clearFilters() {
    HapticFeedback.selectionClick();
    setState(() {
      _region = null;
      _disasterType = null;
      _severity = null;
      _resetWindow();
    });
  }

  /// A single-choice list in a bottom sheet. The first option is the "All"
  /// entry (picks null). Returns the chosen label, or null if dismissed.
  Future<String?> _showPicker({
    required String title,
    required List<String> options,
    required String? current,
    Color? Function(String option)? dotFor,
    String Function(String option)? labelFor,
  }) {
    HapticFeedback.selectionClick();
    final palette = HomePalette.of(context);
    return showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: palette.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * 0.7,
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: palette.ink,
                  ),
                ),
              ),
              Flexible(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                  child: Material(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(20),
                    clipBehavior: Clip.antiAlias,
                    child: ListView.separated(
                      shrinkWrap: true,
                      itemCount: options.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        indent: 16,
                        endIndent: 16,
                        color: palette.border,
                      ),
                      itemBuilder: (_, i) {
                        final value = options[i];
                        final selected = i == 0
                            ? current == null
                            : current == value;
                        final dot = dotFor?.call(value);
                        return ListTile(
                          leading: dot == null
                              ? null
                              : Container(
                                  width: 10,
                                  height: 10,
                                  decoration: BoxDecoration(
                                    color: dot,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                          minLeadingWidth: 10,
                          title: Text(
                            labelFor?.call(value) ?? value,
                            style: TextStyle(
                              fontWeight: selected
                                  ? FontWeight.w700
                                  : FontWeight.w500,
                              color: palette.ink,
                            ),
                          ),
                          trailing: selected
                              ? Icon(
                                  Icons.check_rounded,
                                  color: palette.discIcon,
                                )
                              : null,
                          onTap: () => Navigator.pop(ctx, value),
                        );
                      },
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

  /// The Filters sheet: one row per filter, each opening its picker.
  Future<void> _openFilters() async {
    HapticFeedback.selectionClick();
    final palette = HomePalette.of(context);
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      backgroundColor: palette.background,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) {
          Widget row({
            required IconData icon,
            required String title,
            required String value,
            required bool active,
            required Future<bool> Function() onTap,
          }) => ListTile(
            onTap: () async {
              final changed = await onTap();
              if (changed && ctx.mounted) Navigator.pop(ctx);
            },
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: palette.disc,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 20, color: palette.discIcon),
            ),
            title: Text(
              title,
              style: TextStyle(fontSize: 12.5, color: palette.inkSoft),
            ),
            subtitle: Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: active ? palette.discIcon : palette.ink,
              ),
            ),
            trailing: Icon(Icons.chevron_right_rounded, color: palette.inkSoft),
          );
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Filters',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: palette.ink,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Material(
                    color: palette.surface,
                    borderRadius: BorderRadius.circular(20),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        row(
                          icon: _isLocal
                              ? Icons.place_rounded
                              : Icons.category_rounded,
                          title: _isLocal ? 'Region' : 'Disaster type',
                          value:
                              (_isLocal ? _region : _disasterType) ??
                              (_isLocal ? 'All regions' : 'All types'),
                          active: (_isLocal ? _region : _disasterType) != null,
                          onTap: _pickScopeFilter,
                        ),
                        Divider(
                          height: 1,
                          indent: 72,
                          endIndent: 16,
                          color: palette.border,
                        ),
                        row(
                          icon: Icons.tune_rounded,
                          title: _isLocal ? 'Severity' : 'Alert level',
                          value: _severity == null
                              ? (_isLocal ? 'All levels' : 'All alerts')
                              : (_isLocal ? _severity! : '$_severity alert'),
                          active: _severity != null,
                          onTap: _pickLevel,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<bool> _pickScopeFilter() async {
    final picked = await _showPicker(
      title: _isLocal ? 'Choose a region' : 'Choose a disaster type',
      options: _isLocal ? _malaysiaRegions : _globalDisasterTypes,
      current: _isLocal ? _region : _disasterType,
    );
    if (picked == null || !mounted) return false;
    setState(() {
      final value = picked.startsWith('All') ? null : picked;
      if (_isLocal) {
        _region = value;
      } else {
        _disasterType = value;
      }
      _resetWindow();
    });
    return true;
  }

  Future<bool> _pickLevel() async {
    final all = _isLocal ? 'All levels' : 'All alerts';
    final picked = await _showPicker(
      title: _isLocal ? 'Choose a severity' : 'Choose an alert level',
      options: [all, ...(_isLocal ? _severities : _alertLevels)],
      current: _severity,
      dotFor: (o) => o == all ? null : _levelDot(o),
      labelFor: (o) => o == all || _isLocal ? o : '$o alert',
    );
    if (picked == null || !mounted) return false;
    setState(() {
      _severity = picked == all ? null : picked;
      _resetWindow();
    });
    return true;
  }

  Color _levelDot(String level) => switch (level) {
    'Critical' || 'Red' => AppColors.criticalBrick,
    'High' => AppColors.urgencyRedLight,
    'Medium' || 'Orange' => AppTint.of(context, AppTone.caution).ink,
    'Green' => AppTint.of(context, AppTone.aid).ink,
    _ => HomePalette.of(context).discIcon,
  };

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final palette = HomePalette.of(context);

    return LayoutBuilder(
      builder: (context, constraints) =>
          _buildContent(context, palette, constraints.maxHeight),
    );
  }

  Widget _buildContent(
    BuildContext context,
    HomePalette palette,
    double available,
  ) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 0),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focus,
                  textInputAction: TextInputAction.search,
                  onChanged: _setQuery,
                  onTapOutside: (_) => _focus.unfocus(),
                  style: TextStyle(color: palette.ink),
                  decoration: InputDecoration(
                    hintText: _isLocal
                        ? 'Search a place or hazard'
                        : 'Search a country or disaster',
                    hintStyle: TextStyle(color: palette.inkSoft),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: palette.discIcon,
                    ),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            icon: Icon(
                              Icons.close_rounded,
                              size: 18,
                              color: palette.inkSoft,
                            ),
                            onPressed: () {
                              _controller.clear();
                              _setQuery('');
                            },
                          ),
                    filled: true,
                    fillColor: palette.surface,
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 12,
                      horizontal: 14,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide(
                        color: palette.discIcon,
                        width: 1.5,
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              _FilterButton(count: _activeFilterCount, onTap: _openFilters),
            ],
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          alignment: Alignment.topCenter,
          child: _focus.hasFocus && _query.isEmpty
              ? TextFieldTapRegion(
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxHeight: trendingPanelMaxHeight(
                        available: available,
                        textScale: MediaQuery.textScalerOf(context).scale(1),
                        hasFilterChips: _activeFilterCount > 0,
                      ),
                    ),
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Trending',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: palette.inkSoft,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: _isLocal
                                ? _buildLocalTrendingChips(context, palette)
                                : [
                                    _buildTrendingHintChip(
                                      'Floods',
                                      'Flood',
                                      palette,
                                    ),
                                    _buildTrendingHintChip(
                                      'Cyclones',
                                      'Cyclone',
                                      palette,
                                    ),
                                    _buildTrendingHintChip(
                                      'Earthquakes',
                                      'Earthquake',
                                      palette,
                                    ),
                                    _buildTrendingHintChip(
                                      'Wildfires',
                                      'Wildfire',
                                      palette,
                                    ),
                                  ],
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
        const SizedBox(height: 10),

        // Active filters: tap a chip to change it, its own ✕ removes it.
        // "Clear all" only appears when there is more than one to clear.
        if (_activeFilterCount > 0) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              children: [
                if ((_isLocal ? _region : _disasterType) != null) ...[
                  _ActiveFilterChip(
                    icon: _isLocal
                        ? Icons.place_rounded
                        : Icons.category_rounded,
                    label:
                        '${_isLocal ? 'Region' : 'Type'}: '
                        '${(_isLocal ? _region : _disasterType)!}',
                    onEdit: _pickScopeFilter,
                    onRemove: () => setState(() {
                      if (_isLocal) {
                        _region = null;
                      } else {
                        _disasterType = null;
                      }
                      _resetWindow();
                    }),
                  ),
                  const SizedBox(width: 8),
                ],
                if (_severity != null) ...[
                  _ActiveFilterChip(
                    dot: _levelDot(_severity!),
                    label: _isLocal
                        ? 'Severity: $_severity'
                        : 'Alert: $_severity',
                    onEdit: _pickLevel,
                    onRemove: () => setState(() {
                      _severity = null;
                      _resetWindow();
                    }),
                  ),
                  const SizedBox(width: 8),
                ],
                if (_activeFilterCount > 1)
                  ActionChip(
                    onPressed: _clearFilters,
                    avatar: Icon(
                      Icons.close_rounded,
                      size: 16,
                      color: palette.discIcon,
                    ),
                    label: const Text('Clear all'),
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: palette.discIcon,
                    ),
                    backgroundColor: palette.surface,
                    side: BorderSide(color: palette.border),
                    shape: const StadiumBorder(),
                    visualDensity: VisualDensity.compact,
                  ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 6),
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

  /// Trending chips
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
      final term = (inc.district?.trim().isNotEmpty ?? false)
          ? inc.district!.trim()
          : (inc.state?.trim().isNotEmpty ?? false)
          ? inc.state!.trim()
          : inc.location.split(',').first.trim();
      if (term.isEmpty || !seen.add(term.toLowerCase())) continue;
      chips.add(_buildTrendingHintChip('$term ${inc.type}', term, palette));
    }
    return chips;
  }

  Widget _buildTrendingHintChip(
    String label,
    String queryTerm,
    HomePalette palette,
  ) {
    return Material(
      color: palette.disc,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () {
          HapticFeedback.selectionClick();
          _controller.text = queryTerm;
          _setQuery(queryTerm);
          _focus.unfocus();
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.trending_up_rounded,
                size: 14,
                color: palette.discIcon,
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: palette.discIcon,
                ),
              ),
            ],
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
        padding: EdgeInsets.fromLTRB(20, 8, 20, 120),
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

    if (error != null && items.isEmpty) {
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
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
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
        children: [
          if (_query.trim().isEmpty)
            _InsightSection(scope: widget.scope.toLowerCase()),
          // AI early warnings still matter when nothing is reported yet.
          if (_isLocal && _query.trim().isEmpty) const PredictionStrip(),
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

    final hasActiveFilter =
        _query.trim().isNotEmpty ||
        _severity != null ||
        (_isLocal ? _region != null : _disasterType != null);
    if (hasActiveFilter) {
      return Column(
        children: [
          if (error != null)
            const _ErrorBanner(
              message: 'Feed update unavailable. Retained information may be out of date. Pull to refresh.',
            ),
          Expanded(
            child: ListView.separated(
              controller: _scrollController,
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 120),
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
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                              ),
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
            ),
          ),
        ],
      );
    }

    return ListView(
      controller: _scrollController,
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 120),
      children: [
        if (error != null)
          const _ErrorBanner(
            message: 'Feed update unavailable. Showing retained information that may be out of date. Pull to refresh.',
          ),
        if (_query.trim().isEmpty)
          _InsightSection(scope: widget.scope.toLowerCase()),

        // Predicted (AI, not confirmed) sits above reported incidents.
        if (_isLocal && _query.trim().isEmpty) const PredictionStrip(),

        if (activeItems.isNotEmpty) ...[
          _buildSectionHeader(
            title: 'Needs attention',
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
            title: 'Being monitored',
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
          Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 16,
              color: palette.ink,
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: palette.disc,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '$count',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: palette.discIcon,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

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

class _InsightSection extends StatefulWidget {
  const _InsightSection({required this.scope});

  final String scope;

  @override
  State<_InsightSection> createState() => _InsightSectionState();
}

class _InsightSectionState extends State<_InsightSection> {
  static final _introduced = <String>{};

  bool get _isLocal => widget.scope == 'local';

  IncidentInsight? _insightOf(InsightState s) =>
      _isLocal ? s.localInsight : s.globalInsight;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _maybeIntroduce(_insightOf(context.read<InsightCubit>().state)),
    );
  }

  /// Lets the mascot tell the insight once per scope per session, only while
  /// this page is the one on screen.
  void _maybeIntroduce(IncidentInsight? insight) {
    if (!mounted || insight == null || insight.summary.trim().isEmpty) return;
    if (_introduced.contains(widget.scope)) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? false)) return;
    _introduced.add(widget.scope);
    showInsightMascot(context, insight);
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<InsightCubit, InsightState>(
      listenWhen: (a, b) => _insightOf(a) != _insightOf(b),
      listener: (context, state) => _maybeIntroduce(_insightOf(state)),
      builder: (context, state) {
        final insight = _insightOf(state);
        final loading = _isLocal ? state.isLoadingLocal : state.isLoadingGlobal;
        if (insight == null && !loading) return const SizedBox.shrink();
        // Eases in so the strip "lands" after the mascot tucks away.
        return TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: const Duration(milliseconds: 400),
          curve: Curves.easeOutBack,
          builder: (context, t, child) => Opacity(
            opacity: t.clamp(0.0, 1.0),
            child: Transform.scale(scale: 0.95 + 0.05 * t, child: child),
          ),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: InsightCard(insight: insight, isLoading: loading),
          ),
        );
      },
    );
  }
}

// ─── My Reports Tab ──────────────────────────────────────────────────────────

class _MyReportsPage extends StatelessWidget {
  const _MyReportsPage({required this.onOpen});

  final void Function(dynamic report) onOpen;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.background,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          tooltip: 'Back',
          icon: Icon(Icons.chevron_left, color: palette.ink),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          'My reports',
          style: TextStyle(
            color: palette.ink,
            fontSize: 18,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: BlocBuilder<MyReportsCubit, MyReportsState>(
        builder: (context, state) {
          if (state.isLoading && state.reports.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          if (state.reports.isEmpty) {
            return _EmptyReports();
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
            itemCount: state.reports.length,
            separatorBuilder: (context, index) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final report = state.reports[index];
              return MyReportCard(report: report, onTap: () => onOpen(report));
            },
          );
        },
      ),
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
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: palette.disc,
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.assignment_outlined,
                size: 32,
                color: palette.discIcon,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'No reports yet',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: palette.ink,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Hazards you report appear here, with live status updates.',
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
    const critical = AppColors.criticalBrick;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: critical.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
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
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: palette.disc,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 32, color: palette.discIcon),
          ),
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

/// "Report hazard" button that shrinks to a perfect circle: a custom pill so
/// the collapsed state has equal space on both sides of the icon (the stock
/// extended FAB keeps its label padding when collapsed).
class _ReportButton extends StatelessWidget {
  const _ReportButton({required this.extended, required this.onPressed});

  final bool extended;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Tooltip(
      message: 'Report a disaster hazard',
      child: Material(
        color: palette.primary,
        elevation: 4,
        shadowColor: palette.primary.withValues(alpha: 0.4),
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPressed,
          child: AnimatedSize(
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            child: SizedBox(
              height: 56,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: extended ? 20 : 16),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.add_rounded,
                      color: Colors.white,
                      size: 24,
                    ),
                    if (extended) ...[
                      const SizedBox(width: 8),
                      const Text(
                        'Report hazard',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterButton extends StatelessWidget {
  const _FilterButton({required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    final active = count > 0;
    return Material(
      color: active ? palette.primary : palette.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: SizedBox(
          width: 50,
          height: 48,
          child: Stack(
            alignment: Alignment.center,
            clipBehavior: Clip.none,
            children: [
              Icon(
                Icons.tune_rounded,
                size: 22,
                color: active ? Colors.white : palette.discIcon,
              ),
              if (active)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    width: 16,
                    height: 16,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.urgencyRed,
                      shape: BoxShape.circle,
                      border: Border.all(color: palette.primary, width: 1.5),
                    ),
                    child: Text(
                      '$count',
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
}

/// A filter that is on. Tapping the label opens its picker to change it;
/// the separate ✕ circle removes just this filter.
class _ActiveFilterChip extends StatelessWidget {
  const _ActiveFilterChip({
    required this.label,
    required this.onEdit,
    required this.onRemove,
    this.icon,
    this.dot,
  });

  final String label;
  final Future<bool> Function() onEdit;
  final VoidCallback onRemove;
  final IconData? icon;
  final Color? dot;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Material(
      color: palette.disc,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: onEdit,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 6, 0),
              child: Row(
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: 15, color: palette.discIcon),
                    const SizedBox(width: 6),
                  ],
                  if (dot != null) ...[
                    Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: dot,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                  ],
                  Text(
                    label,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: palette.discIcon,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Semantics(
            button: true,
            label: 'Remove $label',
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: () {
                HapticFeedback.selectionClick();
                onRemove();
              },
              child: Padding(
                padding: const EdgeInsets.fromLTRB(2, 6, 8, 6),
                child: Container(
                  width: 20,
                  height: 20,
                  decoration: BoxDecoration(
                    color: palette.discIcon.withValues(alpha: 0.15),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.close_rounded,
                    size: 13,
                    color: palette.discIcon,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
