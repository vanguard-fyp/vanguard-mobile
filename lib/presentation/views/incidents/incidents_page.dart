import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';

import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/data/model/incident_feed_item.dart';
import 'package:vanguard_mobile/domain/incidents/incident_feed_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/insight_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/my_reports_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/incident_feed_card.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/insight_card.dart';
import 'package:vanguard_mobile/presentation/widgets/cards/my_report_card.dart';
import 'package:vanguard_mobile/presentation/widgets/home/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/sheets/incident_reporter_sheet.dart';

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

  Future<Position?> _bestEffortPosition() async {
    try {
      return await Geolocator.getCurrentPosition();
    } catch (_) {
      return null;
    }
  }

  Future<void> _initialLoad() async {
    final pos = await _bestEffortPosition();
    if (!mounted) return;
    _position = pos;
    context.read<IncidentFeedCubit>().loadFeed(pos);
    context.read<MyReportsCubit>().loadMyReports(_reporterContact());
    context.read<InsightCubit>().loadLocal(
      lat: pos?.latitude,
      lng: pos?.longitude,
    );
    context.read<InsightCubit>().loadGlobal();
  }

  Future<void> _refreshFeed() async {
    final pos = await _bestEffortPosition();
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
                labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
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
      body: TabBarView(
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
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 96),
        child: FloatingActionButton.extended(
          onPressed: () => IncidentReporterSheet.show(context),
          backgroundColor: palette.accent,
          foregroundColor: Colors.white,
          isExtended: _fabExtended,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Report Hazard', style: TextStyle(fontWeight: FontWeight.w700)),
          tooltip: 'Report Hazard',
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
  String _query = '';
  String? _severity;
  String? _region;
  String? _disasterType;

  bool get _isLocal => widget.scope == 'Local';

  List<String> get _severities =>
      _isLocal ? const ['Critical', 'High', 'Medium', 'Low'] : const [];
  List<String> get _alertLevels =>
      _isLocal ? const [] : const ['Red', 'Orange', 'Green'];

  static const _malaysiaRegions = [
    'All Regions',
    'Selangor',
    'Kuala Lumpur',
    'Johor',
    'Penang',
    'Pahang',
    'Perak',
    'Sabah',
    'Sarawak',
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
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final palette = HomePalette.of(context);

    return Column(
      children: [
        // Search Input
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
          child: TextField(
            controller: _controller,
            onChanged: (v) => setState(() => _query = v),
            style: TextStyle(color: palette.ink),
            decoration: InputDecoration(
              hintText: _isLocal
                  ? 'Search incidents, flood, state, description…'
                  : 'Search global disasters (earthquake, typhoon)…',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18),
                      onPressed: () {
                        _controller.clear();
                        setState(() => _query = '');
                      },
                    ),
              filled: true,
              fillColor: palette.surface,
              contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 14),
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

        // Trending Search Hints (Interactive)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                Row(
                  children: [
                    const Icon(Icons.local_fire_department_rounded, color: Color(0xFFEF4444), size: 16),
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
                  _buildTrendingHintChip('Klang Flood', 'Klang', palette),
                  const SizedBox(width: 6),
                  _buildTrendingHintChip('Bukit Antarabangsa', 'Bukit Antarabangsa', palette),
                  const SizedBox(width: 6),
                  _buildTrendingHintChip('SMART Tunnel', 'SMART Tunnel', palette),
                  const SizedBox(width: 6),
                  _buildTrendingHintChip('Segamat Overflow', 'Segamat', palette),
                  const SizedBox(width: 6),
                  _buildTrendingHintChip('Temerloh', 'Temerloh', palette),
                ] else ...[
                  _buildTrendingHintChip('Monsoon Floods', 'Flood', palette),
                  const SizedBox(width: 6),
                  _buildTrendingHintChip('Tropical Cyclones', 'Cyclone', palette),
                  const SizedBox(width: 6),
                  _buildTrendingHintChip('Earthquakes', 'Earthquake', palette),
                  const SizedBox(width: 6),
                  _buildTrendingHintChip('Wildfires', 'Wildfire', palette),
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
                      color: (_isLocal ? _region != null : _disasterType != null)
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
                      icon: Icon(Icons.keyboard_arrow_down_rounded, color: palette.inkSoft, size: 20),
                      style: TextStyle(
                        color: palette.ink,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                      dropdownColor: palette.surface,
                      items: (_isLocal ? _malaysiaRegions : _globalDisasterTypes)
                          .map((val) => DropdownMenuItem(
                                value: val,
                                child: Text(val, overflow: TextOverflow.ellipsis),
                              ))
                          .toList(),
                      onChanged: (val) {
                        setState(() {
                          if (_isLocal) {
                            _region = (val == null || val == 'All Regions') ? null : val;
                          } else {
                            _disasterType = (val == null || val == 'All Types') ? null : val;
                          }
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
                      color: _severity != null ? palette.accent : palette.border,
                    ),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _severity ?? (_isLocal ? 'All Severities' : 'All Alerts'),
                      isExpanded: true,
                      icon: Icon(Icons.keyboard_arrow_down_rounded, color: palette.inkSoft, size: 20),
                      style: TextStyle(
                        color: palette.ink,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                      dropdownColor: palette.surface,
                      items: [
                        DropdownMenuItem(
                          value: _isLocal ? 'All Severities' : 'All Alerts',
                          child: Text(_isLocal ? 'All Severities' : 'All Alerts', overflow: TextOverflow.ellipsis),
                        ),
                        ...(_isLocal ? _severities : _alertLevels).map((s) => DropdownMenuItem(
                              value: s,
                              child: Text(s, overflow: TextOverflow.ellipsis),
                            )),
                      ],
                      onChanged: (val) {
                        setState(() {
                          _severity = (val == null || val.startsWith('All')) ? null : val;
                        });
                      },
                    ),
                  ),
                ),
              ),

              if (_region != null || _disasterType != null || _severity != null) ...[
                const SizedBox(width: 6),
                IconButton(
                  tooltip: 'Reset Filters',
                  icon: const Icon(Icons.filter_alt_off_rounded, size: 20),
                  onPressed: () {
                    setState(() {
                      _region = null;
                      _disasterType = null;
                      _severity = null;
                    });
                  },
                ),
              ],
            ],
          ),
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

  Widget _buildTrendingHintChip(String label, String queryTerm, HomePalette palette) {
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        _controller.text = queryTerm;
        setState(() => _query = queryTerm);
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

  Widget _buildBody(BuildContext context, IncidentFeedState state, HomePalette palette) {
    if (state.isLoading &&
        state.localIncidents.isEmpty &&
        state.globalIncidents.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    final cubit = context.read<IncidentFeedCubit>();
    final List<IncidentFeedItem> items = _isLocal
        ? cubit.localView(
            query: _query,
            severity: _severity,
            region: _region,
          )
        : cubit.globalView(
            query: _query,
            severity: _severity,
            eventType: _disasterType,
          );

    final error = _isLocal ? state.localError : state.globalError;

    // Partition items into Active/High Priority and Monitored/Other
    final activeItems = items.where((item) {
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
    }).toList();

    final otherItems = items.where((item) => !activeItems.contains(item)).toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
      children: [
        if (_query.trim().isEmpty)
          _InsightSection(scope: widget.scope.toLowerCase()),
        if (error != null)
          _ErrorBanner(
            message: _isLocal
                ? 'Local feed offline. Pull to refresh.'
                : 'GDACS telemetry offline. Pull to refresh.',
          ),
        if (items.isEmpty)
          _EmptyState(
            icon: Icons.inbox_rounded,
            message: _query.trim().isEmpty
                ? (_isLocal
                      ? 'No local incidents found in ${_region ?? 'selected filters'}.'
                      : 'No global hazards detected matching criteria.')
                : 'No results found matching "$_query".',
          )
        else ...[
          if (activeItems.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 6, bottom: 8),
              child: Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Color(0xFFEF4444),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    'Active Emergencies & Critical Alerts',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: palette.ink,
                    ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEF4444).withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${activeItems.length} Urgent',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFDC2626),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            for (final item in activeItems)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: IncidentFeedCard(
                  item: item,
                  onTap: () => widget.onOpen(item),
                ),
              ),
          ],
          if (otherItems.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.only(top: 10, bottom: 8),
              child: Row(
                children: [
                  Icon(Icons.shield_outlined, size: 16, color: palette.inkSoft),
                  const SizedBox(width: 6),
                  Text(
                    'Monitored Advisories & Reports',
                    style: TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: palette.inkSoft,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '${otherItems.length} Total',
                    style: TextStyle(fontSize: 11, color: palette.inkSoft),
                  ),
                ],
              ),
            ),
            for (final item in otherItems)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: IncidentFeedCard(
                  item: item,
                  onTap: () => widget.onOpen(item),
                ),
              ),
          ],
        ],
      ],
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
            Icon(
              Icons.assignment_outlined,
              size: 56,
              color: palette.inkSoft,
            ),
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
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFEF4444).withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFEF4444).withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          const Icon(Icons.cloud_off_rounded, size: 16, color: Color(0xFFDC2626)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFFDC2626),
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
