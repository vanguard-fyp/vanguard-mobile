import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:geolocator/geolocator.dart';
import 'package:vanguard_mobile/data/model/incidents/gdacs_event.dart';
import 'package:vanguard_mobile/data/model/incidents/incident_feed_item.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';
import 'package:vanguard_mobile/data/service/incidents/gdacs_service.dart';
import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';

class IncidentFeedState {
  const IncidentFeedState({
    this.localIncidents = const [],
    this.globalIncidents = const [],
    this.mergedFeed = const [],
    this.searchQuery = '',
    this.typeFilter,
    this.severityFilter,
    this.sourceFilter,
    this.isLoading = false,
    this.localError,
    this.globalError,
  });

  final List<LocalIncident> localIncidents;
  final List<GdacsEvent> globalIncidents;
  final List<IncidentFeedItem> mergedFeed;
  final String searchQuery;
  final String? typeFilter;
  final String? severityFilter;
  final String? sourceFilter; // 'Local' | 'Global' | null
  final bool isLoading;
  final String? localError;
  final String? globalError;

  IncidentFeedState copyWith({
    List<LocalIncident>? localIncidents,
    List<GdacsEvent>? globalIncidents,
    List<IncidentFeedItem>? mergedFeed,
    String? searchQuery,
    String? typeFilter,
    bool clearTypeFilter = false,
    String? severityFilter,
    bool clearSeverityFilter = false,
    String? sourceFilter,
    bool clearSourceFilter = false,
    bool? isLoading,
    String? localError,
    String? globalError,
    bool clearLocalError = false,
    bool clearGlobalError = false,
  }) {
    return IncidentFeedState(
      localIncidents: localIncidents ?? this.localIncidents,
      globalIncidents: globalIncidents ?? this.globalIncidents,
      mergedFeed: mergedFeed ?? this.mergedFeed,
      searchQuery: searchQuery ?? this.searchQuery,
      typeFilter: clearTypeFilter ? null : (typeFilter ?? this.typeFilter),
      severityFilter: clearSeverityFilter
          ? null
          : (severityFilter ?? this.severityFilter),
      sourceFilter: clearSourceFilter
          ? null
          : (sourceFilter ?? this.sourceFilter),
      isLoading: isLoading ?? this.isLoading,
      localError: clearLocalError ? null : localError ?? this.localError,
      globalError: clearGlobalError ? null : globalError ?? this.globalError,
    );
  }
}

class IncidentFeedCubit extends Cubit<IncidentFeedState> {
  IncidentFeedCubit(this._incidentService, this._gdacsService)
    : super(const IncidentFeedState());

  final IncidentService _incidentService;
  final GdacsService _gdacsService;
  Timer? _debounce;

  /// Concurrently fetches local and GDACS incidents and merges into a
  /// composite-scored feed. Partial success is acceptable (see error fields).
  Future<void> loadFeed(Position? position) async {
    emit(state.copyWith(isLoading: true));

    String? localError;
    String? globalError;
    final results = await Future.wait([
      _incidentService.fetchAll().catchError((e) {
        localError = e.toString();
        return state.localIncidents;
      }),
      _gdacsService.fetchGlobalAlerts().catchError((Object e) {
        globalError = e.toString();
        return state.globalIncidents;
      }),
    ]);

    final locals = results[0] as List<LocalIncident>;
    final globals = results[1] as List<GdacsEvent>;
    final merged = _merge(locals, globals, position);

    emit(
      state.copyWith(
        localIncidents: locals,
        globalIncidents: globals,
        mergedFeed: _applyFilters(merged),
        isLoading: false,
        localError: localError,
        globalError: globalError,
        clearLocalError: localError == null,
        clearGlobalError: globalError == null,
      ),
    );
  }

  /// Re-scores the already-loaded feed for a newer [position] (no refetch), so
  /// the page can show the feed straight away and refine distance ordering
  /// once a fresh GPS fix arrives.
  void updatePosition(Position? position) {
    if (position == null || state.isLoading) return;
    emit(
      state.copyWith(
        mergedFeed: _applyFilters(
          _merge(state.localIncidents, state.globalIncidents, position),
        ),
        localError: state.localError,
        globalError: state.globalError,
      ),
    );
  }

  /// Debounced 300ms; filters by title, location, type.
  void search(String query) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      emit(
        state.copyWith(
          searchQuery: query,
          mergedFeed: _applyFilters(
            _merge(state.localIncidents, state.globalIncidents, null),
            query: query,
          ),
        ),
      );
    });
  }

  void applyFilter({String? type, String? severity, String? source}) {
    final merged = _merge(state.localIncidents, state.globalIncidents, null);
    final effectiveType = type ?? state.typeFilter;
    final effectiveSeverity = severity ?? state.severityFilter;
    final effectiveSource = source ?? state.sourceFilter;
    emit(
      state.copyWith(
        typeFilter: effectiveType,
        severityFilter: effectiveSeverity,
        sourceFilter: effectiveSource,
        mergedFeed: _applyFilters(
          merged,
          type: effectiveType,
          severity: effectiveSeverity,
          source: effectiveSource,
        ),
      ),
    );
  }

  void clearFilters() {
    final merged = _merge(state.localIncidents, state.globalIncidents, null);
    emit(
      state.copyWith(
        clearTypeFilter: true,
        clearSeverityFilter: true,
        clearSourceFilter: true,
        searchQuery: '',
        mergedFeed: merged,
      ),
    );
  }

  // ── Scoped views (used by the Local / Global sub-tabs) ────────────────────

  /// Returns local incidents as scored feed items, filtered by an optional
  /// [query], [severity], [region], and [type]. Sorted by composite score.
  List<LocalFeedItem> localView({
    String? query,
    String? severity,
    String? region,
    String? type,
  }) {
    final merged = _merge(state.localIncidents, const [], null);
    var filtered = _applyFilters(
      merged,
      query: query ?? '',
      severity: severity,
      type: type,
      source: 'Local',
    ).whereType<LocalFeedItem>();

    if (region != null &&
        region.isNotEmpty &&
        region != 'All' &&
        region != 'All Regions') {
      final r = region.toLowerCase();
      final aliases = <String>{r};
      if (r == 'penang' || r == 'pulau pinang') {
        aliases.addAll(['penang', 'pulau pinang', 'pinang']);
      } else if (r.contains('kuala lumpur')) {
        aliases.addAll(['kuala lumpur', 'kl', 'wp kuala lumpur']);
      } else if (r.contains('putrajaya')) {
        aliases.addAll(['putrajaya', 'wp putrajaya']);
      } else if (r.contains('labuan')) {
        aliases.addAll(['labuan', 'wp labuan']);
      } else if (r.contains('malacca') || r == 'melaka') {
        aliases.addAll(['melaka', 'malacca']);
      }

      filtered = filtered.where((item) {
        final inc = item.incident;
        final state = inc.state?.toLowerCase() ?? '';
        final location = inc.location.toLowerCase();
        final district = inc.district?.toLowerCase() ?? '';
        return aliases.any(
          (a) =>
              state.contains(a) || location.contains(a) || district.contains(a),
        );
      });
    }

    return filtered.toList();
  }

  /// Returns global (GDACS) events as scored feed items, filtered by an
  /// optional [query], [severity] (alert level), and [eventType]. Sorted by composite score.
  List<GlobalFeedItem> globalView({
    String? query,
    String? severity,
    String? eventType,
  }) {
    final merged = _merge(const [], state.globalIncidents, null);
    return _applyFilters(
      merged,
      query: query ?? '',
      severity: severity,
      type: eventType,
      source: 'Global',
    ).whereType<GlobalFeedItem>().toList();
  }

  // ── Private helpers ────────────────────────────────────────────────────

  List<IncidentFeedItem> _merge(
    List<LocalIncident> locals,
    List<GdacsEvent> globals,
    Position? position,
  ) {
    final now = DateTime.now();
    final items = <IncidentFeedItem>[];

    for (final inc in locals) {
      // Citizens only see live incidents — hide resolved/archived/rejected and
      // reports still pending verification.
      if (!_isActiveStatus(inc.status)) continue;
      final sevWeight = _severityWeight(inc.severity);
      final recWeight = _recencyWeight(inc.timestamp, now);
      double score = sevWeight * 0.6 + recWeight * 0.4;
      if (position != null && inc.lat != null && inc.lng != null) {
        final dist = Geolocator.distanceBetween(
          position.latitude,
          position.longitude,
          inc.lat!,
          inc.lng!,
        );
        if (dist <= 100000) score += 0.2; // 100 km proximity bonus
      }
      items.add(LocalFeedItem(incident: inc, compositeScore: score));
    }

    for (final event in globals) {
      final sevWeight = _alertLevelWeight(event.alertLevel);
      final recWeight = _recencyWeight(event.date, now);
      final score = sevWeight * 0.6 + recWeight * 0.4;
      items.add(GlobalFeedItem(event: event, compositeScore: score));
    }

    items.sort((a, b) => b.compositeScore.compareTo(a.compositeScore));
    return items;
  }

  List<IncidentFeedItem> _applyFilters(
    List<IncidentFeedItem> items, {
    String? query,
    String? type,
    String? severity,
    String? source,
  }) {
    final effectiveQuery = (query ?? state.searchQuery).trim().toLowerCase();
    final effectiveType = type ?? state.typeFilter;
    final effectiveSeverity = severity ?? state.severityFilter;
    final effectiveSource = source ?? state.sourceFilter;

    return items.where((item) {
      // Source filter ('Local' | 'Global')
      if (effectiveSource != null && effectiveSource.isNotEmpty) {
        final isLocal = item is LocalFeedItem;
        if (effectiveSource == 'Local' && !isLocal) return false;
        if (effectiveSource == 'Global' && isLocal) return false;
      }

      // Extract searchable/filterable fields per item type.
      final String title;
      final String location;
      final String itemType;
      final String itemSeverity;
      final String extraDetails;
      switch (item) {
        case LocalFeedItem(:final incident):
          title = incident.title;
          location =
              '${incident.location} ${incident.state ?? ''} ${incident.district ?? ''}';
          itemType = incident.type;
          itemSeverity = incident.severity;
          extraDetails = '${incident.description} ${incident.status}';
        case GlobalFeedItem(:final event):
          title = event.title;
          location = event.affectedCountries ?? '';
          // GDACS sends codes (EQ, TC, ...); filter and search on the name.
          itemType = event.hazardName;
          itemSeverity = event.alertLevel ?? '';
          extraDetails = event.description;
      }

      // Query filter — searches across all fields simultaneously.
      if (effectiveQuery.isNotEmpty) {
        final haystack =
            '${title.toLowerCase()} '
            '${location.toLowerCase()} '
            '${itemType.toLowerCase()} '
            '${itemSeverity.toLowerCase()} '
            '${extraDetails.toLowerCase()}';
        if (!haystack.contains(effectiveQuery)) return false;
      }

      // Type filter.
      if (effectiveType != null && effectiveType.isNotEmpty) {
        if (itemType.toLowerCase() != effectiveType.toLowerCase()) {
          return false;
        }
      }

      // Severity filter.
      if (effectiveSeverity != null && effectiveSeverity.isNotEmpty) {
        if (itemSeverity.toLowerCase() != effectiveSeverity.toLowerCase()) {
          return false;
        }
      }

      return true;
    }).toList();
  }

  /// Only verified/active operational statuses are shown to citizens. Hides
  /// Resolved, Archived, Rejected and Unverified/Pending Verification reports.
  static bool _isActiveStatus(String status) {
    final s = status.toLowerCase().trim();
    const hidden = {
      'resolved',
      'archived',
      'rejected',
      'unverified',
      'pending verification',
      'pending',
      'closed',
    };
    return !hidden.contains(s);
  }

  /// The most relevant local incidents right now (already active-filtered and
  /// composite-scored), for the Trending row. Returns up to [limit].
  List<LocalIncident> trendingLocal({int limit = 6}) {
    return _merge(
      state.localIncidents,
      const [],
      null,
    ).whereType<LocalFeedItem>().map((e) => e.incident).take(limit).toList();
  }

  double _severityWeight(String severity) => switch (severity.toLowerCase()) {
    'critical' => 1.0,
    'high' => 0.75,
    'medium' => 0.5,
    _ => 0.25,
  };

  double _alertLevelWeight(String? level) => switch (level?.toLowerCase()) {
    'red' => 1.0,
    'orange' => 0.75,
    'green' => 0.25,
    _ => 0.5,
  };

  double _recencyWeight(DateTime ts, DateTime now) {
    final hours = now.difference(ts).inHours.clamp(0, 72);
    return 1.0 - (hours / 72.0);
  }

  @override
  Future<void> close() {
    _debounce?.cancel();
    return super.close();
  }
}
