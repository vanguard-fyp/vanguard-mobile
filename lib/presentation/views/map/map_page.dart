import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

import 'package:vanguard_mobile/core/theme/app_semantic_colors.dart';
import 'package:vanguard_mobile/core/theme/severity_colors.dart';
import 'package:vanguard_mobile/data/model/map/affected_area.dart';
import 'package:vanguard_mobile/data/model/map/evacuation_route.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';
import 'package:vanguard_mobile/data/model/map/map_poi.dart';
import 'package:vanguard_mobile/data/service/map/nominatim_search_service.dart';
import 'package:vanguard_mobile/data/service/map/osrm_routing_service.dart';
import 'package:vanguard_mobile/domain/map/map_data_cubit.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/map/affected_area_sheet.dart';
import 'package:vanguard_mobile/presentation/widgets/map/evacuation_route_sheet.dart';
import 'package:vanguard_mobile/presentation/widgets/map/layer_toggle_panel.dart';
import 'package:vanguard_mobile/presentation/widgets/map/poi_bottom_sheet.dart';

/// Navigation phases for the Waze/Google-style turn-by-turn flow.
enum NavPhase { none, preview, following }

/// Public entry point for the Map tab.
///
/// The map is rendered with [FlutterMap] over OpenStreetMap tiles — an open
/// source, offline-friendly basemap that needs no API key, which suits a
/// disaster-response app better than a commercial provider.
class MapPage extends StatelessWidget {
  const MapPage({super.key});

  @override
  Widget build(BuildContext context) {
    // MapDataCubit is provided globally in main.dart.
    return const MapView();
  }
}

class MapView extends StatefulWidget {
  const MapView({super.key});

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> with AutomaticKeepAliveClientMixin {
  final MapController _mapController = MapController();
  final OsrmRoutingService _routing = OsrmRoutingService();
  final NominatimSearchService _search = NominatimSearchService();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  Timer? _searchDebounce;
  List<PlaceSuggestion> _suggestions = const [];
  // Action FABs start expanded (with labels) then collapse to icons so they
  // don't crowd the right edge or overrun with long labels.
  bool _fabsCollapsed = false;
  Timer? _fabCollapseTimer;
  bool _mapReady = false;
  Position? _currentPosition;
  String? _currentAddress;
  bool _isLoading = true;
  String? _errorMessage;

  /// The drawn route polyline (shelter/search/evac destination).
  List<LatLng> _shelterRoute = const [];
  bool _isRouting = false;
  String? _routeDestName; // e.g. shelter or searched place name
  LatLng? _searchMarker;
  String? _searchMarkerName;
  bool _searching = false;
  StreamSubscription<Position>? _positionStreamSubscription;

  // ── Navigation (Waze/Google-style) ─────────────────────────────────────────
  // Two phases:
  //  * NavPhase.preview  — third-person overview: route candidates drawn,
  //    distance/ETA card, pick the best route, "Start" button.
  //  * NavPhase.following — first-person: camera follows & rotates with the
  //    user, current turn banner, live ETA, "Exit".
  NavPhase _navPhase = NavPhase.none;
  List<RouteResult> _routeCandidates = const [];
  int _selectedRoute = 0;
  LatLng? _navDestination;
  int _currentStepIndex = 0;

  // Route request timeout guard.
  static const Duration _routeTimeout = Duration(seconds: 12);

  RouteResult? get _activeRoute =>
      (_routeCandidates.isNotEmpty && _selectedRoute < _routeCandidates.length)
      ? _routeCandidates[_selectedRoute]
      : null;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    // Load POIs and active incidents as soon as the page mounts.
    context.read<MapDataCubit>().loadMapData();
    _initializeLocation();
    // Rebuild the search bar when focus changes so the suggestions dropdown
    // shows on focus and hides on blur.
    _searchFocus.addListener(() {
      if (mounted) setState(() {});
    });
    // Collapse the labelled FABs to icons after a few seconds.
    _fabCollapseTimer = Timer(const Duration(seconds: 4), () {
      if (mounted) setState(() => _fabsCollapsed = true);
    });
  }

  @override
  void dispose() {
    _positionStreamSubscription?.cancel();
    _searchDebounce?.cancel();
    _fabCollapseTimer?.cancel();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  // ── Location bootstrap ────────────────────────────────────────────────────

  Future<void> _initializeLocation() async {
    Position? position;
    try {
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (serviceEnabled) {
        LocationPermission permission = await Geolocator.checkPermission();
        if (permission == LocationPermission.denied) {
          permission = await Geolocator.requestPermission();
        }
        if (permission != LocationPermission.denied &&
            permission != LocationPermission.deniedForever) {
          position = await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.high,
              timeLimit: Duration(seconds: 6),
            ),
          );
        }
      }
    } catch (_) {}

    // Fallback default coordinates (Shah Alam / Klang Valley) if GPS is offline
    // or unpermitted.
    position ??= Position(
      latitude: 3.0738,
      longitude: 101.5183,
      timestamp: DateTime.now(),
      accuracy: 100.0,
      altitude: 0.0,
      altitudeAccuracy: 0.0,
      heading: 0.0,
      headingAccuracy: 0.0,
      speed: 0.0,
      speedAccuracy: 0.0,
    );

    if (mounted) {
      setState(() {
        _currentPosition = position;
        _isLoading = false;
        _errorMessage = null;
      });

      _getAddressFromCoordinates();
      _moveCamera(LatLng(position.latitude, position.longitude), 14);
      _startLocationUpdates();
    }
  }

  void _startLocationUpdates() {
    const LocationSettings locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 10,
    );

    _positionStreamSubscription =
        Geolocator.getPositionStream(locationSettings: locationSettings)
            .listen((Position position) {
              if (!mounted) return;
              setState(() => _currentPosition = position);
              if (_navPhase == NavPhase.following) {
                _updateNavigationProgress(position);
              } else {
                _getAddressFromCoordinates();
              }
            });
  }

  Future<void> _getAddressFromCoordinates() async {
    if (_currentPosition == null) return;

    try {
      List<Placemark> placemarks = await Geocoding().placemarkFromCoordinates(
        _currentPosition!.latitude,
        _currentPosition!.longitude,
      );

      if (placemarks.isNotEmpty && mounted) {
        final place = placemarks.first;
        setState(() {
          _currentAddress = [
            place.subLocality,
            place.locality,
            place.country,
          ].where((e) => e != null && e.isNotEmpty).join(', ');
        });
      }
    } catch (e) {
      // Address is optional — fail silently.
    }
  }

  // ── Camera helpers ─────────────────────────────────────────────────────────

  void _moveCamera(LatLng target, double zoom) {
    if (!_mapReady) return;
    _mapController.move(target, zoom);
  }

  void _goToCurrentLocation() {
    if (_currentPosition != null) {
      _moveCamera(
        LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
        15,
      );
    }
  }

  void _fitRouteBounds(LatLng origin, LatLng destination) {
    if (!_mapReady) return;
    final bounds = LatLngBounds(origin, destination);
    _mapController.fitCamera(
      CameraFit.bounds(bounds: bounds, padding: const EdgeInsets.all(60)),
    );
  }

  // ── Category / severity → colour + icon mapping ────────────────────────────

  /// Normalises a raw POI category into its layer key
  /// (`Shelter`, `Hospital`, `LogisticsHub`, `RoadClosure`).
  String _layerKeyForCategory(String category) {
    switch (category.toLowerCase().replaceAll(' ', '')) {
      case 'shelter':
        return 'Shelter';
      case 'hospital':
        return 'Hospital';
      case 'logisticshub':
        return 'LogisticsHub';
      case 'roadclosure':
        return 'RoadClosure';
      default:
        return category;
    }
  }

  Color _poiColor(String layerKey) {
    final sem = AppSemanticColors.of(context);
    final cs = Theme.of(context).colorScheme;
    switch (layerKey) {
      case 'Shelter':
        return sem.success;
      case 'Hospital':
        return cs.primary;
      case 'LogisticsHub':
        return sem.warning;
      case 'RoadClosure':
        return cs.error;
      default:
        return sem.warning;
    }
  }

  IconData _poiIcon(String layerKey) {
    switch (layerKey) {
      case 'Shelter':
        return Icons.night_shelter_rounded;
      case 'Hospital':
        return Icons.local_hospital_rounded;
      case 'LogisticsHub':
        return Icons.local_shipping_rounded;
      case 'RoadClosure':
        return Icons.do_not_disturb_on_rounded;
      default:
        return Icons.place_rounded;
    }
  }

  bool _isActiveShelter(MapPoi poi) {
    return _layerKeyForCategory(poi.category) == 'Shelter' &&
        poi.status.toLowerCase().contains('active');
  }

  double _severityFillOpacity(String severity) {
    switch (severity.toLowerCase().trim()) {
      case 'critical':
        return 0.42;
      case 'high':
        return 0.34;
      case 'medium':
        return 0.26;
      default:
        return 0.20;
    }
  }

  /// Centroid of an affected area (polygon average, or the circle centre) —
  /// used to anchor a tappable severity label so users don't have to hit the
  /// exact shape.
  LatLng? _areaCenter(AffectedArea area) {
    if (area.isCircle && area.centerLat != null && area.centerLng != null) {
      return LatLng(area.centerLat!, area.centerLng!);
    }
    if (area.polygon.isNotEmpty) {
      double lat = 0, lng = 0;
      for (final p in area.polygon) {
        lat += p.lat;
        lng += p.lng;
      }
      return LatLng(lat / area.polygon.length, lng / area.polygon.length);
    }
    return null;
  }

  Color _routeColor(String? safetyLevel) {
    final sem = AppSemanticColors.of(context);
    switch (safetyLevel?.toLowerCase().trim()) {
      case 'safe':
        return sem.success;
      case 'avoid':
        return Theme.of(context).colorScheme.error;
      case 'caution':
      default:
        return sem.warning;
    }
  }

  // ── Layer builders (flutter_map) ───────────────────────────────────────────

  List<Marker> _buildMarkers(MapDataState state) {
    final markers = <Marker>[];

    // Current-location marker.
    if (_currentPosition != null) {
      markers.add(
        Marker(
          point: LatLng(
            _currentPosition!.latitude,
            _currentPosition!.longitude,
          ),
          width: 26,
          height: 26,
          child: _CurrentLocationDot(
            color: Theme.of(context).colorScheme.primary,
          ),
        ),
      );
    }

    // Search result marker.
    if (_searchMarker != null) {
      markers.add(
        Marker(
          point: _searchMarker!,
          width: 40,
          height: 48,
          alignment: Alignment.topCenter,
          child: _MapPin(
            color: Theme.of(context).colorScheme.primary,
            icon: Icons.place_rounded,
            onTap: () => _drawRoute(
              _searchMarker!,
              destinationName: _searchMarkerName ?? 'Destination',
            ),
          ),
        ),
      );
    }

    // POI markers.
    for (final poi in state.pois) {
      final layerKey = _layerKeyForCategory(poi.category);
      if (!state.visibleLayers.contains(layerKey)) continue;
      final color = _poiColor(layerKey);
      markers.add(
        Marker(
          point: LatLng(poi.lat, poi.lng),
          width: 40,
          height: 48,
          alignment: Alignment.topCenter,
          child: _MapPin(
            color: color,
            icon: _poiIcon(layerKey),
            onTap: () => _onPoiTapped(poi),
          ),
        ),
      );
    }

    // Incident markers.
    if (state.visibleLayers.contains('incidents')) {
      for (final incident in state.activeIncidents) {
        final lat = incident.lat;
        final lng = incident.lng;
        if (lat == null || lng == null) continue;
        final color = severityColor(context, incident.severity);
        markers.add(
          Marker(
            point: LatLng(lat, lng),
            width: 40,
            height: 48,
            alignment: Alignment.topCenter,
            child: _MapPin(
              color: color,
              icon: Icons.warning_amber_rounded,
              onTap: () => _onIncidentTapped(incident),
            ),
          ),
        );
      }
    }

    // Affected-area severity labels — a tappable chip at each area's centre so
    // its disaster type + level is legible and easy to open (no need to hit
    // the exact polygon/circle edge).
    if (state.visibleLayers.contains('affectedAreas')) {
      for (final area in state.affectedAreas) {
        final center = _areaCenter(area);
        if (center == null) continue;
        final color = severityColor(context, area.severity);
        markers.add(
          Marker(
            point: center,
            width: 150,
            height: 30,
            child: _AreaLabel(
              text: '${area.disasterType} · ${area.severity}',
              color: color,
              onTap: () => _onAffectedAreaTapped(area),
            ),
          ),
        );
      }
    }

    return markers;
  }

  List<Polygon> _buildAffectedPolygons(MapDataState state) {
    if (!state.visibleLayers.contains('affectedAreas')) return const [];
    final polygons = <Polygon>[];
    for (final area in state.affectedAreas) {
      if (!area.isCircle && area.polygon.length >= 3) {
        final color = severityColor(context, area.severity);
        polygons.add(
          Polygon(
            points: area.polygon
                .map((p) => LatLng(p.lat, p.lng))
                .toList(growable: false),
            borderColor: color,
            borderStrokeWidth: 3,
            pattern: StrokePattern.dashed(segments: const [10, 6]),
            color: color.withValues(alpha: _severityFillOpacity(area.severity)),
          ),
        );
      }
    }
    return polygons;
  }

  List<CircleMarker> _buildAffectedCircles(MapDataState state) {
    if (!state.visibleLayers.contains('affectedAreas')) return const [];
    final circles = <CircleMarker>[];
    for (final area in state.affectedAreas) {
      if (area.isCircle && area.radiusMeters != null) {
        final color = severityColor(context, area.severity);
        circles.add(
          CircleMarker(
            point: LatLng(area.centerLat!, area.centerLng!),
            radius: area.radiusMeters!,
            useRadiusInMeter: true,
            borderColor: color,
            borderStrokeWidth: 3,
            color: color.withValues(alpha: _severityFillOpacity(area.severity)),
          ),
        );
      }
    }
    return circles;
  }

  List<Polyline> _buildPolylines(MapDataState state) {
    final lines = <Polyline>[];

    // AI evacuation routes.
    if (state.visibleLayers.contains('evacRoutes')) {
      for (final route in state.evacuationRoutes) {
        if (route.points.length < 2) continue;
        lines.add(
          Polyline(
            points: route.points
                .map((p) => LatLng(p.lat, p.lng))
                .toList(growable: false),
            color: _routeColor(route.safetyLevel),
            strokeWidth: 5,
            pattern: const StrokePattern.dotted(),
          ),
        );
      }
    }

    // Manual shelter route.
    if (_shelterRoute.length >= 2) {
      lines.add(
        Polyline(
          points: _shelterRoute,
          color: Theme.of(context).colorScheme.primary,
          strokeWidth: 5,
        ),
      );
    }

    return lines;
  }

  // ── Map tap → hit-test overlays (flutter_map has no per-shape onTap) ────────

  void _onMapTap(MapDataState state, LatLng latlng) {
    if (state.visibleLayers.contains('evacRoutes')) {
      for (final route in state.evacuationRoutes) {
        if (route.points.length < 2) continue;
        if (_isNearPolyline(
          latlng,
          route.points.map((p) => LatLng(p.lat, p.lng)).toList(),
        )) {
          _onEvacRouteTapped(route);
          return;
        }
      }
    }

    if (state.visibleLayers.contains('affectedAreas')) {
      for (final area in state.affectedAreas) {
        if (area.isCircle && area.radiusMeters != null) {
          final d = const Distance().as(
            LengthUnit.Meter,
            latlng,
            LatLng(area.centerLat!, area.centerLng!),
          );
          if (d <= area.radiusMeters!) {
            _onAffectedAreaTapped(area);
            return;
          }
        } else if (area.polygon.length >= 3) {
          if (_isPointInPolygon(
            latlng,
            area.polygon.map((p) => LatLng(p.lat, p.lng)).toList(),
          )) {
            _onAffectedAreaTapped(area);
            return;
          }
        }
      }
    }
  }

  /// Ray-casting point-in-polygon test.
  bool _isPointInPolygon(LatLng point, List<LatLng> polygon) {
    var inside = false;
    var j = polygon.length - 1;
    for (var i = 0; i < polygon.length; i++) {
      final xi = polygon[i].longitude, yi = polygon[i].latitude;
      final xj = polygon[j].longitude, yj = polygon[j].latitude;
      final intersect =
          ((yi > point.latitude) != (yj > point.latitude)) &&
          (point.longitude <
              (xj - xi) * (point.latitude - yi) / (yj - yi) + xi);
      if (intersect) inside = !inside;
      j = i;
    }
    return inside;
  }

  /// True when [point] is within ~40m of any segment of [line].
  bool _isNearPolyline(LatLng point, List<LatLng> line) {
    const distance = Distance();
    const thresholdMeters = 40.0;
    for (var i = 0; i < line.length - 1; i++) {
      final segMid = LatLng(
        (line[i].latitude + line[i + 1].latitude) / 2,
        (line[i].longitude + line[i + 1].longitude) / 2,
      );
      // Cheap proximity check against segment endpoints + midpoint.
      if (distance.as(LengthUnit.Meter, point, line[i]) <= thresholdMeters ||
          distance.as(LengthUnit.Meter, point, line[i + 1]) <=
              thresholdMeters ||
          distance.as(LengthUnit.Meter, point, segMid) <= thresholdMeters) {
        return true;
      }
    }
    return false;
  }

  // ── Sheet handlers ─────────────────────────────────────────────────────────

  void _onAffectedAreaTapped(AffectedArea area) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => AffectedAreaSheet(area: area),
    );
  }

  void _onEvacRouteTapped(EvacuationRoute route) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => EvacuationRouteSheet(
        route: route,
        onNavigate: route.points.length >= 2
            ? () {
                Navigator.pop(sheetCtx);
                _followEvacRoute(route);
              }
            : null,
      ),
    );
  }

  /// Enters navigation following an AI-recommended evacuation route. The route
  /// geometry and ETA come straight from the recommendation (already based on
  /// current conditions), so we build the nav phases from its own points.
  void _followEvacRoute(EvacuationRoute route) {
    final pts = route.points
        .map((p) => LatLng(p.lat, p.lng))
        .toList(growable: false);
    if (pts.length < 2) return;

    final distanceKm = route.distanceKm ?? _polylineLengthKm(pts);
    final etaSeconds =
        (route.etaMinutes ?? (distanceKm / 40 * 60).round()) * 60;

    final result = RouteResult(
      points: pts,
      distanceMeters: distanceKm * 1000,
      durationSeconds: etaSeconds.toDouble(),
      steps: [
        RouteStep(
          instruction: (route.recommendation?.isNotEmpty ?? false)
              ? route.recommendation!
              : 'Follow the recommended evacuation route',
          distanceMeters: distanceKm * 1000,
          location: pts.first,
          modifier: null,
          maneuverType: 'depart',
        ),
        RouteStep(
          instruction: 'Arrive at ${route.destinationName ?? 'safe zone'}',
          distanceMeters: 0,
          location: pts.last,
          modifier: null,
          maneuverType: 'arrive',
        ),
      ],
    );

    setState(() {
      _navDestination = pts.last;
      _routeDestName = route.destinationName ?? route.name;
      _routeCandidates = [result];
      _selectedRoute = 0;
      _shelterRoute = pts;
      _navPhase = NavPhase.preview;
    });
    _fitBoundsForRoute(pts);
  }

  double _polylineLengthKm(List<LatLng> pts) {
    const distance = Distance();
    var meters = 0.0;
    for (var i = 0; i < pts.length - 1; i++) {
      meters += distance.as(LengthUnit.Meter, pts[i], pts[i + 1]);
    }
    return meters / 1000;
  }

  void _onPoiTapped(MapPoi poi) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => PoiBottomSheet(poi: poi),
    );

    // Active shelters offer an in-map route from the current location.
    if (_isActiveShelter(poi)) {
      _drawRoute(LatLng(poi.lat, poi.lng), destinationName: poi.name);
    }
  }

  void _onIncidentTapped(LocalIncident incident) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final badgeColor = severityColor(context, incident.severity);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(sheetContext).viewInsets.bottom + 24,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 16),
                  decoration: BoxDecoration(
                    color: cs.onSurfaceVariant.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              Text(
                incident.title.isNotEmpty ? incident.title : 'Incident',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: badgeColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      incident.severity.isNotEmpty
                          ? incident.severity
                          : 'Unknown',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: badgeColor,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    incident.type,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _incidentDetailRow(
                context,
                Icons.people_alt_rounded,
                'Affected population',
                incident.affectedPopulation?.toString() ?? 'Not available',
              ),
              const SizedBox(height: 12),
              _incidentDetailRow(
                context,
                Icons.priority_high_rounded,
                'AI priority score',
                incident.aiPriorityScore != null
                    ? '${incident.aiPriorityScore} / 100'
                    : 'Not available',
              ),
              const SizedBox(height: 20),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    context.push('/incidents/${incident.id}');
                  },
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: const Text('View Details'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: cs.primary,
                    foregroundColor: cs.onPrimary,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _incidentDetailRow(
    BuildContext context,
    IconData icon,
    String label,
    String value,
  ) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 20, color: cs.onSurfaceVariant),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(value, style: theme.textTheme.bodyLarge),
            ],
          ),
        ),
      ],
    );
  }

  // ── Layer panel & refresh ────────────────────────────────────────────────

  void _openLayerPanel() {
    final cubit = context.read<MapDataCubit>();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) =>
          BlocProvider.value(value: cubit, child: const LayerTogglePanel()),
    );
  }

  /// Quick navigation sheet — the global bottom nav bar is hidden on the map,
  /// so this restores one-tap access to the other tabs.
  void _openMapNav() {
    final cs = Theme.of(context).colorScheme;
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        Widget tile(IconData icon, String label, String route) => ListTile(
          leading: Icon(icon, color: cs.primary),
          title: Text(label),
          onTap: () {
            Navigator.pop(sheetCtx);
            context.go(route);
          },
        );
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: cs.onSurfaceVariant.withValues(alpha: 0.4),
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 8),
              tile(Icons.home_rounded, 'Home', '/home'),
              tile(Icons.search_rounded, 'Incidents', '/search'),
              tile(Icons.person_rounded, 'Profile', '/profile'),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  void _openShelterDirectory(MapDataState state) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final shelters = state.pois
        .where((p) => _layerKeyForCategory(p.category) == 'Shelter')
        .toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.55,
          minChildSize: 0.35,
          maxChildSize: 0.85,
          expand: false,
          builder: (_, scrollController) {
            return Column(
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    margin: const EdgeInsets.only(top: 12, bottom: 12),
                    decoration: BoxDecoration(
                      color: cs.onSurfaceVariant.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 4,
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.night_shelter_rounded, color: cs.primary),
                      const SizedBox(width: 8),
                      Text(
                        'Nearby Evacuation Shelters',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const Spacer(),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: cs.primaryContainer,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${shelters.length} Found',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: cs.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(),
                Expanded(
                  child: shelters.isEmpty
                      ? Center(
                          child: Text(
                            'No relief shelters located in active layer.\nCheck Map Layers toggle.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: cs.onSurfaceVariant),
                          ),
                        )
                      : ListView.separated(
                          controller: scrollController,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          itemCount: shelters.length,
                          separatorBuilder: (_, index) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final s = shelters[index];
                            double? distKm;
                            if (_currentPosition != null) {
                              final distMeters = Geolocator.distanceBetween(
                                _currentPosition!.latitude,
                                _currentPosition!.longitude,
                                s.lat,
                                s.lng,
                              );
                              distKm = distMeters / 1000.0;
                            }
                            final capacityStr = s.capacityMax != null
                                ? 'Cap: ${s.capacityCurrent ?? 0}/${s.capacityMax}'
                                : 'Active Shelter';
                            return Card(
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                                side: BorderSide(
                                  color: cs.outlineVariant.withValues(
                                    alpha: 0.5,
                                  ),
                                ),
                              ),
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: AppSemanticColors.of(context)
                                      .success
                                      .withValues(alpha: 0.15),
                                  child: Icon(
                                    Icons.night_shelter_rounded,
                                    color: AppSemanticColors.of(context)
                                        .success,
                                  ),
                                ),
                                title: Text(
                                  s.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                subtitle: Text(
                                  '${s.status} • $capacityStr'
                                  '${distKm != null ? ' • ${distKm.toStringAsFixed(1)} km' : ''}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: cs.onSurfaceVariant,
                                  ),
                                ),
                                trailing: IconButton(
                                  icon: Icon(
                                    Icons.directions_rounded,
                                    color: cs.primary,
                                  ),
                                  tooltip: 'Route to Shelter',
                                  onPressed: () {
                                    Navigator.pop(ctx);
                                    _drawRoute(
                                      LatLng(s.lat, s.lng),
                                      destinationName: s.name,
                                    );
                                  },
                                ),
                                onTap: () {
                                  Navigator.pop(ctx);
                                  _moveCamera(LatLng(s.lat, s.lng), 16);
                                  _onPoiTapped(s);
                                },
                              ),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _refreshMapData() async {
    final messenger = ScaffoldMessenger.of(context);
    final cubit = context.read<MapDataCubit>();
    await cubit.refresh();
    if (!mounted) return;
    final error = cubit.state.error;
    if (error != null) {
      messenger.showSnackBar(
        SnackBar(
          content: Text('Failed to refresh map data: $error'),
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  // ── Routing (real-world roads via open-source OSRM) ────────────────────────

  /// Fetches route candidates from the current location to [destination] and
  /// enters the third-person PREVIEW phase (route drawn, distance/ETA card,
  /// alternatives, "Start"). Falls back to a straight guide if routing fails.
  Future<void> _drawRoute(LatLng destination, {String? destinationName}) async {
    if (_currentPosition == null) return;

    final origin = LatLng(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
    );

    setState(() {
      _isRouting = true;
      _routeDestName = destinationName ?? 'Destination';
      _navDestination = destination;
    });

    try {
      final results = await _routing.routes(
        origin: origin,
        destination: destination,
        timeout: _routeTimeout,
      );

      if (!mounted) return;

      if (results.isNotEmpty && results.first.points.length >= 2) {
        setState(() {
          _routeCandidates = results;
          _selectedRoute = 0;
          _shelterRoute = results.first.points;
          _isRouting = false;
          _navPhase = NavPhase.preview;
        });
        _fitBoundsForRoute(results.first.points);
      } else {
        _drawStraightGuide(origin, destination);
      }
    } on TimeoutException {
      if (!mounted) return;
      _drawStraightGuide(origin, destination);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Routing timed out — showing a direct guide line.'),
          duration: Duration(seconds: 3),
        ),
      );
    } catch (_) {
      if (!mounted) return;
      _drawStraightGuide(origin, destination);
    }
  }

  void _selectCandidate(int index) {
    if (index < 0 || index >= _routeCandidates.length) return;
    setState(() {
      _selectedRoute = index;
      _shelterRoute = _routeCandidates[index].points;
    });
    _fitBoundsForRoute(_routeCandidates[index].points);
  }

  /// Enters first-person FOLLOWING mode: the camera tracks the user's position
  /// at street zoom and the turn banner advances as they progress.
  void _startNavigation() {
    if (_activeRoute == null) return;
    setState(() {
      _navPhase = NavPhase.following;
      _currentStepIndex = 0;
    });
    if (_currentPosition != null) {
      _moveCamera(
        LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
        17,
      );
    }
  }

  void _exitNavigation() {
    setState(() {
      _navPhase = NavPhase.none;
      _routeCandidates = const [];
      _shelterRoute = const [];
      _routeDestName = null;
      _navDestination = null;
      _currentStepIndex = 0;
    });
  }

  /// Advances the active turn-by-turn step as the user nears each maneuver
  /// point. Called from the location stream while following.
  void _updateNavigationProgress(Position pos) {
    final route = _activeRoute;
    if (_navPhase != NavPhase.following || route == null) return;
    final here = LatLng(pos.latitude, pos.longitude);
    const distance = Distance();

    // Advance the step when within ~30m of the current maneuver point.
    if (_currentStepIndex < route.steps.length) {
      final step = route.steps[_currentStepIndex];
      final d = distance.as(LengthUnit.Meter, here, step.location);
      if (d < 30 && _currentStepIndex < route.steps.length - 1) {
        setState(() => _currentStepIndex++);
      }
    }

    // Keep the camera on the user while following.
    _moveCamera(here, 17);

    // Arrival check.
    if (_navDestination != null) {
      final toDest = distance.as(LengthUnit.Meter, here, _navDestination!);
      if (toDest < 40) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('You have arrived at your destination.'),
          ),
        );
        _exitNavigation();
      }
    }
  }

  /// Finds the nearest active shelter (great-circle distance) and routes to it.
  Future<void> _routeToNearestShelter(MapDataState state) async {
    if (_currentPosition == null) return;
    final origin = LatLng(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
    );

    final shelters = state.pois
        .where((p) => _layerKeyForCategory(p.category) == 'Shelter')
        .toList();

    if (shelters.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No shelters available to route to.')),
      );
      return;
    }

    const distance = Distance();
    shelters.sort((a, b) {
      final da = distance.as(LengthUnit.Meter, origin, LatLng(a.lat, a.lng));
      final db = distance.as(LengthUnit.Meter, origin, LatLng(b.lat, b.lng));
      return da.compareTo(db);
    });

    final nearest = shelters.first;
    await _drawRoute(
      LatLng(nearest.lat, nearest.lng),
      destinationName: nearest.name,
    );
  }

  /// Straight dashed guide fallback when road routing is unavailable.
  void _drawStraightGuide(LatLng origin, LatLng destination) {
    final points = <LatLng>[origin];
    final latDiff = destination.latitude - origin.latitude;
    final lngDiff = destination.longitude - origin.longitude;
    for (int i = 1; i <= 8; i++) {
      final progress = i / 9.0;
      points.add(
        LatLng(
          origin.latitude + (latDiff * progress),
          origin.longitude + (lngDiff * progress),
        ),
      );
    }
    points.add(destination);
    final meters = Distance().as(LengthUnit.Meter, origin, destination);
    final result = RouteResult(
      points: points,
      distanceMeters: meters,
      durationSeconds: meters / 11.0, // ~40 km/h rough estimate
      steps: [
        RouteStep(
          instruction: 'Head toward your destination',
          distanceMeters: meters,
          location: origin,
          modifier: null,
          maneuverType: 'depart',
        ),
        RouteStep(
          instruction: 'Arrive at your destination',
          distanceMeters: 0,
          location: destination,
          modifier: null,
          maneuverType: 'arrive',
        ),
      ],
    );
    setState(() {
      _routeCandidates = [result];
      _selectedRoute = 0;
      _shelterRoute = points;
      _isRouting = false;
      _navPhase = NavPhase.preview;
    });
    _fitRouteBounds(origin, destination);
  }

  void _fitBoundsForRoute(List<LatLng> points) {
    if (!_mapReady || points.isEmpty) return;
    _mapController.fitCamera(
      CameraFit.coordinates(
        coordinates: points,
        padding: const EdgeInsets.fromLTRB(60, 120, 60, 220),
      ),
    );
  }

  // ── Search + autocomplete (open-source Nominatim geocoder) ─────────────────

  /// Debounced live autocomplete as the user types.
  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    final q = value.trim();
    if (q.length < 3) {
      setState(() {
        _suggestions = const [];
        _searching = false;
      });
      return;
    }
    setState(() => _searching = true);
    _searchDebounce = Timer(const Duration(milliseconds: 350), () async {
      try {
        final results = await _search.search(q);
        if (!mounted) return;
        setState(() {
          _suggestions = results;
          _searching = false;
        });
      } catch (_) {
        if (!mounted) return;
        setState(() {
          _suggestions = const [];
          _searching = false;
        });
      }
    });
  }

  /// Selects a suggestion: drop a marker, recentre, dismiss the dropdown, and
  /// route to it from the current location (Waze/Google-Maps style). If a
  /// route was already active it is replaced with the new destination.
  void _selectSuggestion(PlaceSuggestion s) {
    _searchController.text = s.primary;
    _searchFocus.unfocus();
    setState(() {
      _searchMarker = s.location;
      _searchMarkerName = s.primary;
      _suggestions = const [];
    });
    _moveCamera(s.location, 15);
    // Auto-route to the chosen destination when we know where the user is.
    if (_currentPosition != null) {
      _drawRoute(s.location, destinationName: s.primary);
    }
  }

  /// Submit (keyboard "search"): pick the first suggestion if available,
  /// otherwise run a one-shot geocode.
  Future<void> _submitSearch(String query) async {
    final q = query.trim();
    if (q.isEmpty) return;
    if (_suggestions.isNotEmpty) {
      _selectSuggestion(_suggestions.first);
      return;
    }
    _searchFocus.unfocus();
    setState(() => _searching = true);
    try {
      final results = await _search.search(q, limit: 1);
      if (!mounted) return;
      if (results.isEmpty) {
        setState(() => _searching = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('No place found for "$q".')));
        return;
      }
      _selectSuggestion(results.first);
      setState(() => _searching = false);
    } catch (_) {
      if (!mounted) return;
      setState(() => _searching = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Search failed. Check your connection.')),
      );
    }
  }

  void _clearSearch() {
    _searchController.clear();
    _searchDebounce?.cancel();
    setState(() {
      _searchMarker = null;
      _searchMarkerName = null;
      _suggestions = const [];
      _searching = false;
    });
  }

  // ── Build ───────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required for AutomaticKeepAliveClientMixin
    final cs = Theme.of(context).colorScheme;

    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Map')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: cs.primary),
              const SizedBox(height: 16),
              const Text('Getting your location...'),
            ],
          ),
        ),
      );
    }

    if (_errorMessage != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Map')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.error_outline, size: 64, color: cs.error),
              const SizedBox(height: 16),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(color: cs.error),
              ),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  setState(() {
                    _isLoading = true;
                    _errorMessage = null;
                  });
                  _initializeLocation();
                },
                child: const Text('Retry'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Geolocator.openLocationSettings(),
                child: const Text('Open Location Settings'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Geolocator.openAppSettings(),
                child: const Text('Open App Settings'),
              ),
            ],
          ),
        ),
      );
    }

    if (_currentPosition == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Map')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: cs.primary),
              const SizedBox(height: 16),
              const Text('Loading map...'),
            ],
          ),
        ),
      );
    }

    final initialPosition = LatLng(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
    );

    final palette = HomePalette.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(
          'Map',
          style: TextStyle(fontWeight: FontWeight.w800, color: palette.ink),
        ),
        actions: [
          BlocBuilder<MapDataCubit, MapDataState>(
            buildWhen: (a, b) => a.isLoading != b.isLoading,
            builder: (context, state) {
              return IconButton(
                icon: state.isLoading
                    ? SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: cs.onSurface,
                        ),
                      )
                    : const Icon(Icons.refresh),
                onPressed: state.isLoading ? null : _refreshMapData,
                tooltip: 'Refresh map data',
              );
            },
          ),
        ],
      ),
      body: BlocConsumer<MapDataCubit, MapDataState>(
        listenWhen: (a, b) => a.error != b.error && b.error != null,
        listener: (context, state) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Failed to load map data: ${state.error}'),
              duration: const Duration(seconds: 3),
            ),
          );
        },
        builder: (context, state) {
          return Stack(
            children: [
              FlutterMap(
                mapController: _mapController,
                options: MapOptions(
                  initialCenter: initialPosition,
                  initialZoom: 15,
                  minZoom: 3,
                  maxZoom: 18,
                  onMapReady: () => _mapReady = true,
                  onTap: (_, latlng) => _onMapTap(state, latlng),
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.vanguard.mobile',
                    maxZoom: 19,
                  ),
                  PolygonLayer(polygons: _buildAffectedPolygons(state)),
                  CircleLayer(circles: _buildAffectedCircles(state)),
                  PolylineLayer(polylines: _buildPolylines(state)),
                  MarkerLayer(markers: _buildMarkers(state)),
                  // OSM attribution (required by the tile usage policy).
                  const RichAttributionWidget(
                    attributions: [
                      TextSourceAttribution('© OpenStreetMap contributors'),
                    ],
                  ),
                ],
              ),

              // ── Idle overlays (hidden during navigation) ──────────────────
              if (_navPhase == NavPhase.none) ...[
                // Search bar + address, at the top.
                Positioned(
                  top: 12,
                  left: 16,
                  right: 16,
                  child: _buildSearchBar(cs),
                ),
                // On-map navigation affordance (bottom-left) since the global
                // nav bar is hidden on the map.
                Positioned(
                  left: 16,
                  bottom: 20,
                  child: SafeArea(
                    top: false,
                    child: FloatingActionButton.small(
                      heroTag: 'map_nav_fab',
                      onPressed: _openMapNav,
                      backgroundColor: cs.surface,
                      foregroundColor: cs.primary,
                      tooltip: 'Navigate',
                      child: const Icon(Icons.apps_rounded),
                    ),
                  ),
                ),
              ],

              // ── Preview phase (third-person overview) ─────────────────────
              if (_navPhase == NavPhase.preview)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 20,
                  child: _buildPreviewPanel(cs),
                ),

              // ── Following phase (first-person turn-by-turn) ───────────────
              if (_navPhase == NavPhase.following) ...[
                Positioned(
                  top: 12,
                  left: 12,
                  right: 12,
                  child: _buildTurnBanner(cs),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 20,
                  child: _buildFollowFooter(cs),
                ),
              ],
            ],
          );
        },
      ),
      // The bottom nav bar is hidden on the map, so only a small safe-area gap.
      floatingActionButton: _navPhase != NavPhase.none
          ? null
          : Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: BlocBuilder<MapDataCubit, MapDataState>(
                builder: (context, state) {
                  return Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      _CollapsibleFab(
                        heroTag: 'map_route_fab',
                        collapsed: _fabsCollapsed,
                        color: cs.primary,
                        foreground: cs.onPrimary,
                        icon: Icons.navigation_rounded,
                        label: 'Nearest Shelter',
                        busy: _isRouting,
                        onPressed: _isRouting
                            ? null
                            : () => _routeToNearestShelter(state),
                      ),
                      const SizedBox(height: 10),
                      _CollapsibleFab(
                        heroTag: 'map_shelters_fab',
                        collapsed: _fabsCollapsed,
                        color: AppSemanticColors.of(context).success,
                        foreground: Colors.white,
                        icon: Icons.night_shelter_rounded,
                        label: 'Shelters',
                        onPressed: () => _openShelterDirectory(state),
                      ),
                      const SizedBox(height: 10),
                      FloatingActionButton.small(
                        heroTag: 'map_layers_fab',
                        onPressed: _openLayerPanel,
                        backgroundColor: cs.secondaryContainer,
                        foregroundColor: cs.onSecondaryContainer,
                        tooltip: 'Map layers',
                        child: const Icon(Icons.layers_rounded),
                      ),
                      const SizedBox(height: 10),
                      FloatingActionButton.small(
                        heroTag: 'map_location_fab',
                        onPressed: _goToCurrentLocation,
                        tooltip: 'Go to my location',
                        child: const Icon(Icons.my_location),
                      ),
                    ],
                  );
                },
              ),
            ),
    );
  }

  Widget _buildSearchBar(ColorScheme cs) {
    final showSuggestions = _searchFocus.hasFocus && _suggestions.isNotEmpty;
    return Column(
      children: [
        Material(
          elevation: 3,
          borderRadius: BorderRadius.circular(14),
          color: cs.surface,
          child: TextField(
            controller: _searchController,
            focusNode: _searchFocus,
            textInputAction: TextInputAction.search,
            onChanged: _onSearchChanged,
            onSubmitted: _submitSearch,
            onTap: () => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search a place or address…',
              prefixIcon: _searching
                  ? const Padding(
                      padding: EdgeInsets.all(12),
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  : const Icon(Icons.search_rounded),
              suffixIcon: _searchController.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: _clearSearch,
                    ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 4),
              filled: true,
              fillColor: cs.surface,
            ),
          ),
        ),

        // Autocomplete suggestions dropdown (Google-Maps style).
        if (showSuggestions) ...[
          const SizedBox(height: 6),
          Material(
            elevation: 4,
            borderRadius: BorderRadius.circular(14),
            color: cs.surface,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 260),
              child: ListView.separated(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                itemCount: _suggestions.length,
                separatorBuilder: (_, index) => Divider(
                  height: 1,
                  color: cs.outlineVariant.withValues(alpha: 0.3),
                ),
                itemBuilder: (context, index) {
                  final s = _suggestions[index];
                  return ListTile(
                    dense: true,
                    leading: Icon(
                      Icons.location_on_outlined,
                      color: cs.primary,
                      size: 20,
                    ),
                    title: Text(
                      s.primary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 13.5,
                      ),
                    ),
                    subtitle: s.secondary.isEmpty
                        ? null
                        : Text(
                            s.secondary,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              color: cs.onSurfaceVariant,
                            ),
                          ),
                    onTap: () => _selectSuggestion(s),
                  );
                },
              ),
            ),
          ),
        ] else if (_currentAddress != null) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: cs.surface.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.location_on, size: 15, color: cs.primary),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    _currentAddress!,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  // ── Navigation panels ──────────────────────────────────────────────────

  /// Third-person route overview: destination, distance/ETA/arrival, route
  /// alternatives to pick the best one, and Start / Cancel.
  Widget _buildPreviewPanel(ColorScheme cs) {
    final route = _activeRoute;
    if (route == null) return const SizedBox.shrink();

    return Material(
      elevation: 6,
      borderRadius: BorderRadius.circular(20),
      color: cs.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.place_rounded, color: cs.primary, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _routeDestName ?? 'Destination',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 15,
                    ),
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded),
                  tooltip: 'Cancel',
                  onPressed: _exitNavigation,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Text(
                  route.etaLabel,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: cs.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${route.distanceLabel} · arrive ${route.arrivalLabel}',
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                ),
              ],
            ),

            // Route alternatives (pick the best).
            if (_routeCandidates.length > 1) ...[
              const SizedBox(height: 12),
              SizedBox(
                height: 34,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _routeCandidates.length,
                  separatorBuilder: (_, index) => const SizedBox(width: 8),
                  itemBuilder: (context, i) {
                    final r = _routeCandidates[i];
                    final selected = i == _selectedRoute;
                    return ChoiceChip(
                      label: Text(
                        i == 0 ? 'Best · ${r.etaLabel}' : 'Alt · ${r.etaLabel}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: selected ? Colors.white : cs.onSurface,
                        ),
                      ),
                      selected: selected,
                      showCheckmark: false,
                      selectedColor: cs.primary,
                      backgroundColor: cs.surfaceContainerHighest,
                      onSelected: (_) => _selectCandidate(i),
                    );
                  },
                ),
              ),
            ],

            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _startNavigation,
                style: FilledButton.styleFrom(
                  backgroundColor: cs.primary,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: const Icon(Icons.navigation_rounded),
                label: const Text(
                  'Start',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// First-person current-maneuver banner shown at the top while following.
  Widget _buildTurnBanner(ColorScheme cs) {
    final route = _activeRoute;
    final step = (route != null && _currentStepIndex < route.steps.length)
        ? route.steps[_currentStepIndex]
        : null;

    return SafeArea(
      bottom: false,
      child: Material(
        elevation: 8,
        borderRadius: BorderRadius.circular(18),
        color: cs.primary,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Icon(
                _maneuverIcon(step?.maneuverType, step?.modifier),
                color: Colors.white,
                size: 34,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (step != null)
                      Text(
                        step.distanceLabel,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    Text(
                      step?.instruction ?? 'Proceed to route',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        height: 1.2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// First-person footer: live ETA/distance + Exit.
  Widget _buildFollowFooter(ColorScheme cs) {
    final route = _activeRoute;
    return Material(
      elevation: 8,
      borderRadius: BorderRadius.circular(18),
      color: cs.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    route?.etaLabel ?? '',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: cs.primary,
                    ),
                  ),
                  Text(
                    route == null
                        ? ''
                        : '${route.distanceLabel} · arrive ${route.arrivalLabel}',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            FilledButton.tonalIcon(
              onPressed: _exitNavigation,
              icon: const Icon(Icons.close_rounded, size: 18),
              label: const Text('Exit'),
            ),
          ],
        ),
      ),
    );
  }

  IconData _maneuverIcon(String? type, String? modifier) {
    if (type == 'arrive') return Icons.flag_rounded;
    if (type == 'depart') return Icons.my_location_rounded;
    if (type == 'roundabout' || type == 'rotary') {
      return Icons.roundabout_left_rounded;
    }
    switch (modifier) {
      case 'left':
      case 'sharp left':
      case 'slight left':
        return Icons.turn_left_rounded;
      case 'right':
      case 'sharp right':
      case 'slight right':
        return Icons.turn_right_rounded;
      case 'uturn':
        return Icons.u_turn_left_rounded;
      default:
        return Icons.straight_rounded;
    }
  }
}

// ─── Marker widgets ──────────────────────────────────────────────────────────

/// A teardrop map pin with a category icon, tappable via a wrapping gesture
/// detector (flutter_map markers have no built-in onTap).
class _MapPin extends StatelessWidget {
  const _MapPin({required this.color, required this.icon, required this.onTap});

  final Color color;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: CustomPaint(
        painter: _PinPainter(color),
        child: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Icon(icon, color: Colors.white, size: 18),
        ),
      ),
    );
  }
}

class _PinPainter extends CustomPainter {
  _PinPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final w = size.width;
    final r = w / 2;
    final center = Offset(w / 2, r);

    // Circular head.
    canvas.drawCircle(center, r, paint);

    // Tail (triangle) pointing down.
    final path = ui.Path()
      ..moveTo(w / 2 - r * 0.55, r * 1.35)
      ..lineTo(w / 2, size.height)
      ..lineTo(w / 2 + r * 0.55, r * 1.35)
      ..close();
    canvas.drawPath(path, paint);

    // Subtle white ring.
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..color = Colors.white.withValues(alpha: 0.9)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5,
    );
  }

  @override
  bool shouldRepaint(covariant _PinPainter oldDelegate) =>
      oldDelegate.color != color;
}

/// A FAB that shows a label initially then animates down to an icon-only
/// button, so long labels (e.g. "Nearest Shelter") don't crowd the edge.
class _CollapsibleFab extends StatelessWidget {
  const _CollapsibleFab({
    required this.heroTag,
    required this.collapsed,
    required this.color,
    required this.foreground,
    required this.icon,
    required this.label,
    required this.onPressed,
    this.busy = false,
  });

  final String heroTag;
  final bool collapsed;
  final Color color;
  final Color foreground;
  final IconData icon;
  final String label;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final iconWidget = busy
        ? SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: foreground),
          )
        : Icon(icon, size: 20);

    if (collapsed) {
      return FloatingActionButton(
        heroTag: heroTag,
        onPressed: onPressed,
        backgroundColor: color,
        foregroundColor: foreground,
        tooltip: label,
        child: iconWidget,
      );
    }

    return FloatingActionButton.extended(
      heroTag: heroTag,
      onPressed: onPressed,
      backgroundColor: color,
      foregroundColor: foreground,
      icon: iconWidget,
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
    );
  }
}

/// A tappable severity chip anchored at an affected area's centre.
class _AreaLabel extends StatelessWidget {
  const _AreaLabel({
    required this.text,
    required this.color,
    required this.onTap,
  });

  final String text;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: Colors.white, width: 1.5),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                color: Colors.white,
                size: 13,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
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

/// Pulsing "you are here" dot.
class _CurrentLocationDot extends StatelessWidget {
  const _CurrentLocationDot({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.4),
            blurRadius: 8,
            spreadRadius: 2,
          ),
        ],
      ),
    );
  }
}
