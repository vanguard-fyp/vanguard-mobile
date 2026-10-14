import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:vanguard_mobile/core/theme/app_semantic_colors.dart';
import 'package:vanguard_mobile/core/theme/severity_colors.dart';
import 'package:vanguard_mobile/data/model/map/affected_area.dart';
import 'package:vanguard_mobile/data/model/map/evacuation_route.dart';
import 'package:vanguard_mobile/data/model/emergency_contact/nearby_contact.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';
import 'package:vanguard_mobile/data/service/map/nominatim_search_service.dart';
import 'package:vanguard_mobile/data/service/map/osrm_routing_service.dart';
import 'package:vanguard_mobile/domain/map/map_data_cubit.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/map/affected_area_sheet.dart';
import 'package:vanguard_mobile/presentation/widgets/map/evacuation_route_sheet.dart';
import 'package:vanguard_mobile/presentation/widgets/map/layer_toggle_panel.dart';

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

  /// True once a real GPS fix is known (false while showing the default
  /// placeholder position when location is off or denied).
  bool _hasGpsFix = false;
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
    // Location is resolved first; loadMapData is called inside
    // _initializeLocation once we have real GPS coords so Overpass
    // queries run at the correct position.
    _initializeLocation();
    _searchFocus.addListener(() {
      if (mounted) setState(() {});
    });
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
    // or unpermitted. Only for centring the map: the evacuation planner never
    // plans from this placeholder (see [_hasGpsFix]).
    _hasGpsFix = position != null;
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

      // Load map data (Overpass OSM + incidents) centred on the resolved
      // position. This is the first real load — doing it here ensures
      // Overpass queries the correct area instead of the default fallback.
      // Map layers first; then quietly prepare the AI evacuation plans for all
      // three tabs so the planner opens without waiting (reused while the user
      // stays nearby, re-analysed after moving).
      final cubit = context.read<MapDataCubit>();
      final origin = position;
      cubit
          .loadMapData(lat: origin.latitude, lng: origin.longitude)
          .whenComplete(() {
            if (_hasGpsFix) {
              cubit.prefetchEvacuationPlans(
                lat: origin.latitude,
                lng: origin.longitude,
              );
            }
          });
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
              setState(() {
                _currentPosition = position;
                _hasGpsFix = true;
              });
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

  // ── Facility (Overpass OSM public services) helpers ───────────────────────

  Color _facilityColor(String category) {
    final sem = AppSemanticColors.of(context);
    final cs = Theme.of(context).colorScheme;
    switch (category.toLowerCase().trim()) {
      case 'shelter':
        return sem.success; // green — safe evacuation shelter
      case 'hospital':
        return cs.error; // red — critical medical care
      case 'clinic':
        return cs.primary; // blue — general health
      case 'pharmacy':
        return Colors.teal.shade700; // teal — pharmacy
      case 'fire & rescue':
      case 'fire station':
        return Colors.deepOrange; // orange — fire station
      case 'police':
      case 'police station':
        return Colors.indigo; // indigo — police
      default:
        return cs.onSurfaceVariant;
    }
  }

  IconData _facilityIcon(String category) {
    switch (category.toLowerCase().trim()) {
      case 'shelter':
        return Icons.night_shelter_rounded;
      case 'hospital':
        return Icons.local_hospital_rounded;
      case 'clinic':
        return Icons.medical_services_rounded;
      case 'pharmacy':
        return Icons.local_pharmacy_rounded;
      case 'fire & rescue':
      case 'fire station':
        return Icons.local_fire_department_rounded;
      case 'police':
      case 'police station':
        return Icons.local_police_rounded;
      default:
        return Icons.place_rounded;
    }
  }

  String _facilityShortLabel(String category) {
    switch (category.toLowerCase().trim()) {
      case 'shelter':
        return 'Shelter';
      case 'hospital':
        return 'Hospital';
      case 'clinic':
        return 'Clinic';
      case 'pharmacy':
        return 'Pharmacy';
      case 'fire & rescue':
      case 'fire station':
        return 'Fire Stn';
      case 'police':
      case 'police station':
        return 'Police';
      default:
        return category;
    }
  }

  /// Maps a [NearbyContact.category] string to the per-category OSM layer key
  /// used in [MapDataState.visibleLayers].
  String _osmLayerKeyForFacility(String category) {
    switch (category.toLowerCase().trim()) {
      case 'shelter':
        return 'OsmShelter';
      case 'hospital':
        return 'OsmHospital';
      case 'clinic':
        return 'OsmClinic';
      case 'pharmacy':
        return 'OsmPharmacy';
      case 'fire & rescue':
      case 'fire station':
        return 'OsmFireStation';
      case 'police':
      case 'police station':
        return 'OsmPolice';
      default:
        return 'OsmShelter';
    }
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

    // Public facility markers from Overpass OSM — each category has its own
    // layer key so they can be toggled independently.
    for (final fac in state.facilities) {
      final lat = fac.lat;
      final lng = fac.lng;
      if (lat == null || lng == null) continue;
      final layerKey = _osmLayerKeyForFacility(fac.category);
      if (!state.visibleLayers.contains(layerKey)) continue;
      final color = _facilityColor(fac.category);
      markers.add(
        Marker(
          point: LatLng(lat, lng),
          width: 64,
          height: 72,
          alignment: Alignment.topCenter,
          child: _FacilityPin(
            color: color,
            icon: _facilityIcon(fac.category),
            label: _facilityShortLabel(fac.category),
            onTap: () => _onFacilityTapped(fac),
          ),
        ),
      );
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

  /// Enters navigation for an AI-recommended evacuation route.
  ///
  /// The AI recommendation gives us the destination (and rationale); to draw a
  /// real, road-following highlighted route we reuse [_drawRoute] — the same
  /// OSRM-backed machinery as the shelter / search "directions" flows — so the
  /// solid blue primary polyline is rendered exactly like the direct-go button.
  /// Falls back to the recommendation's own geometry only when we can't route
  /// (no current position).
  void _followEvacRoute(EvacuationRoute route) {
    final pts = route.points
        .map((p) => LatLng(p.lat, p.lng))
        .toList(growable: false);
    if (pts.isEmpty) return;

    final destination = pts.last;
    final destName = route.destinationName ?? route.name;

    // Preferred path: fetch a real OSRM road route from the citizen's current
    // location to the recommended destination and draw it highlighted blue.
    if (_currentPosition != null) {
      _drawRoute(destination, destinationName: destName);
      return;
    }

    // Fallback: no GPS — draw the recommendation's raw geometry as-is.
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
      _navDestination = destination;
      _routeDestName = destName;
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

  /// "View AI-Recommended Evacuation Route" flow.
  ///
  /// Opens the planner sheet straight away. Plans for all three needs are
  /// prefetched in the background once the map has loaded, so each tab is
  /// usually ready instantly; a tab that is not ready yet shows its own small
  /// loading state instead of blocking the whole screen.
  void _openEvacuationRoutePlanner(MapDataState state) {
    // Ensure the layer is visible so the chosen route is actually drawn.
    if (!state.visibleLayers.contains('evacRoutes')) {
      context.read<MapDataCubit>().toggleLayer('evacRoutes');
    }
    final position = _currentPosition;
    if (position == null || !_hasGpsFix) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Turn on location so we can find the nearest safe place.',
          ),
        ),
      );
      return;
    }

    final cubit = context.read<MapDataCubit>();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => _EvacRoutePlannerSheet(
        // Uses the user's live position at the time each tab is requested.
        loadPlan: (need, force) => cubit.planEvacuation(
          lat: (_currentPosition ?? position).latitude,
          lng: (_currentPosition ?? position).longitude,
          need: need,
          forceRefresh: force,
        ),
        onNoRoute: () {
          Navigator.pop(sheetCtx);
          _showNoRouteGuidance();
        },
        onSelect: (route) {
          // Single tap on a recommended destination immediately draws the real
          // road route (highlighted blue), like the direct-go button.
          Navigator.pop(sheetCtx);
          _followEvacRoute(route);
        },
      ),
    );
  }

  /// Exception path E1: no safe or valid evacuation route could be generated.
  /// Surfaces the limitation and directs the citizen to official guidance.
  void _showNoRouteGuidance() {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.of(sheetCtx).viewInsets.bottom + 24,
          left: 20,
          right: 20,
          top: 20,
        ),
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
            Row(
              children: [
                Icon(Icons.wrong_location_rounded, color: cs.error),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No safe evacuation route available',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'The routing service could not identify a safe, valid route from '
              'your current location right now. Conditions may be changing '
              'rapidly.',
              style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
            ),
            const SizedBox(height: 16),
            _guidanceTile(
              cs,
              Icons.night_shelter_rounded,
              'Head to the nearest listed shelter on the map and monitor its status.',
            ),
            _guidanceTile(
              cs,
              Icons.campaign_rounded,
              'Follow official NADMA / JKM announcements and local authority directions.',
            ),
            _guidanceTile(
              cs,
              Icons.call_rounded,
              'In a life-threatening emergency call 999 (MERS 999).',
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () {
                  Navigator.pop(sheetCtx);
                  _openFacilityDirectory(context.read<MapDataCubit>().state);
                },
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                ),
                icon: const Icon(Icons.medical_services_rounded),
                label: const Text(
                  'View nearby facilities',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Widget _guidanceTile(ColorScheme cs, IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: cs.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
          ),
        ],
      ),
    );
  }

  void _onFacilityTapped(NearbyContact fac) {
    final color = _facilityColor(fac.category);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => _FacilityDetailSheet(
        fac: fac,
        color: color,
        icon: _facilityIcon(fac.category),
        userPosition: _currentPosition != null
            ? LatLng(_currentPosition!.latitude, _currentPosition!.longitude)
            : null,
        onDirections: (fac.lat != null && fac.lng != null)
            ? () {
                Navigator.pop(sheetCtx);
                _drawRoute(
                  LatLng(fac.lat!, fac.lng!),
                  destinationName: fac.name,
                );
              }
            : null,
      ),
    );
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
      useSafeArea: true,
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

  void _openFacilityDirectory(MapDataState state) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _FacilityDirectorySheet(
        facilities: state.facilities,
        userPosition: _currentPosition != null
            ? LatLng(_currentPosition!.latitude, _currentPosition!.longitude)
            : null,
        onSelectFacility: (fac) {
          if (fac.lat != null && fac.lng != null) {
            _moveCamera(LatLng(fac.lat!, fac.lng!), 16);
          }
          _onFacilityTapped(fac);
        },
        onRouteFacility: (fac) {
          if (fac.lat != null && fac.lng != null) {
            _drawRoute(LatLng(fac.lat!, fac.lng!), destinationName: fac.name);
          }
        },
        facilityColor: _facilityColor,
        facilityIcon: _facilityIcon,
      ),
    );
  }

  Future<void> _refreshMapData() async {
    final messenger = ScaffoldMessenger.of(context);
    final cubit = context.read<MapDataCubit>();
    await cubit.refresh(
      lat: _currentPosition?.latitude,
      lng: _currentPosition?.longitude,
    );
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
                if (state.unavailable.isNotEmpty)
                  Positioned(
                    left: 72,
                    right: 16,
                    bottom: 20,
                    child: SafeArea(
                      top: false,
                      child: _DataUnavailableBanner(
                        layers: state.unavailable,
                        onRetry: _refreshMapData,
                      ),
                    ),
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
                      // AI-recommended evacuation route (primary blue). This
                      // replaces the old separate "Nearest Shelter" direct-go
                      // button — picking a recommended destination draws the
                      // real road route just like the old button did.
                      _CollapsibleFab(
                        heroTag: 'map_evac_ai_fab',
                        collapsed: _fabsCollapsed,
                        color: cs.primary,
                        foreground: cs.onPrimary,
                        icon: Icons.route_rounded,
                        label: 'AI Evac Route',
                        busy: state.isLoading || _isRouting,
                        onPressed: (state.isLoading || _isRouting)
                            ? null
                            : () => _openEvacuationRoutePlanner(state),
                      ),
                      const SizedBox(height: 10),
                      _CollapsibleFab(
                        heroTag: 'map_facilities_fab',
                        collapsed: _fabsCollapsed,
                        color: AppSemanticColors.of(context).success,
                        foreground: Colors.white,
                        icon: Icons.medical_services_rounded,
                        label: 'Facilities',
                        onPressed: () => _openFacilityDirectory(state),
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

/// A labeled facility map pin: larger colored pin head with icon + white
/// category label badge below. Much more readable than a plain icon pin.
class _FacilityPin extends StatelessWidget {
  const _FacilityPin({
    required this.color,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Color color;
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Pin head — slightly larger than a standard _MapPin.
          SizedBox(
            width: 44,
            height: 52,
            child: CustomPaint(
              painter: _PinPainter(color),
              child: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Icon(icon, color: Colors.white, size: 20),
              ),
            ),
          ),
          // Label badge below the pin tip.
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(6),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.3),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 8,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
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

/// Picker sheet for the "View AI-Recommended Evacuation Route" flow.
///
/// Three tabs (Safe shelter / Medical help / Medicine). Each tab's plan is
/// requested once through [loadPlan] (the cubit returns the prefetched or
/// cached plan instantly when available) and kept for the life of the sheet,
/// so switching tabs never re-analyses. Only a tab whose plan is still being
/// worked out shows a small loading state. The sheet sizes itself to its
/// content, capped at 85% of the screen.
class _EvacRoutePlannerSheet extends StatefulWidget {
  const _EvacRoutePlannerSheet({
    required this.loadPlan,
    required this.onSelect,
    required this.onNoRoute,
  });

  /// Returns the plan for a need ('shelter' | 'medical' | 'medicine').
  final Future<List<EvacuationRoute>> Function(String need, bool forceRefresh)
  loadPlan;
  final void Function(EvacuationRoute) onSelect;

  /// Shows official guidance when no safe shelter can be reached (E1).
  final VoidCallback onNoRoute;

  @override
  State<_EvacRoutePlannerSheet> createState() => _EvacRoutePlannerSheetState();
}

class _EvacRoutePlannerSheetState extends State<_EvacRoutePlannerSheet> {
  static const _needs = [
    ('shelter', 'Safe shelter', Icons.night_shelter_rounded),
    ('medical', 'Medical help', Icons.local_hospital_rounded),
    ('medicine', 'Medicine', Icons.medication_rounded),
  ];

  String _need = 'shelter';
  final Map<String, Future<List<EvacuationRoute>>> _plans = {};

  Future<List<EvacuationRoute>> _plan(String need, {bool force = false}) {
    if (force || !_plans.containsKey(need)) {
      _plans[need] = widget
          .loadPlan(need, force)
          .then(
            (routes) => routes
                .where((r) => r.safetyLevel?.toLowerCase().trim() != 'avoid')
                .toList(),
          );
    }
    return _plans[need]!;
  }

  Color _safetyColor(BuildContext context, String? level) {
    final cs = Theme.of(context).colorScheme;
    final sem = AppSemanticColors.of(context);
    switch (level?.toLowerCase().trim()) {
      case 'safe':
        return sem.success;
      case 'avoid':
        return cs.error;
      default:
        return sem.warning;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final maxHeight = MediaQuery.of(context).size.height * 0.85;
    final plan = _plan(_need);

    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                children: [
                  Icon(Icons.auto_awesome_rounded, color: cs.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'AI-Recommended Evacuation Routes',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Re-analyse now',
                    icon: const Icon(Icons.refresh_rounded),
                    onPressed: () => setState(() => _plan(_need, force: true)),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Real places near you, ranked on travel time, hazard zones on the way and fit for what you need',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Row(
                children: [
                  for (final (key, label, icon) in _needs) ...[
                    ChoiceChip(
                      avatar: Icon(icon, size: 16),
                      label: Text(label),
                      selected: _need == key,
                      onSelected: (sel) {
                        if (sel) setState(() => _need = key);
                      },
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
            Flexible(
              child: AnimatedSize(
                duration: const Duration(milliseconds: 220),
                curve: Curves.easeOut,
                alignment: Alignment.topCenter,
                child: FutureBuilder<List<EvacuationRoute>>(
                  key: ValueKey(plan),
                  future: plan,
                  builder: (context, snap) {
                    if (snap.connectionState != ConnectionState.done) {
                      return _status(
                        context,
                        icon: null,
                        text: 'Finding the most suitable places for you…',
                      );
                    }
                    if (snap.hasError) {
                      return _status(
                        context,
                        icon: Icons.cloud_off_rounded,
                        text: 'Evacuation planner unavailable right now. Check your connection and try again, or call 999 if you need urgent help.',
                        action: TextButton.icon(
                          onPressed: () =>
                              setState(() => _plan(_need, force: true)),
                          icon: const Icon(Icons.refresh_rounded),
                          label: const Text('Try again'),
                        ),
                      );
                    }
                    final routes = snap.data ?? const <EvacuationRoute>[];
                    if (routes.isEmpty) {
                      return _status(
                        context,
                        icon: Icons.search_off_rounded,
                        text: _need == 'shelter'
                            ? 'No safe shelter can be reached from here right now.'
                            : 'No reachable place of this type nearby. Try another option above, or call 999 if you need urgent help.',
                        action: _need == 'shelter'
                            ? FilledButton.tonal(
                                onPressed: widget.onNoRoute,
                                child: const Text('What to do now'),
                              )
                            : null,
                      );
                    }
                    return _routeList(context, routes);
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _status(
    BuildContext context, {
    required IconData? icon,
    required String text,
    Widget? action,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 16, 24, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon == null)
            const SizedBox(
              width: 28,
              height: 28,
              child: CircularProgressIndicator(strokeWidth: 3),
            )
          else
            Icon(icon, size: 32, color: cs.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(
            text,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
          if (action != null) ...[const SizedBox(height: 8), action],
        ],
      ),
    );
  }

  Widget _routeList(BuildContext context, List<EvacuationRoute> routes) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final best = routes.first;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      children: [
        if (best.recommendation?.isNotEmpty ?? false)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cs.primaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lightbulb_outline_rounded,
                  size: 18,
                  color: cs.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    best.recommendation!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurface,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (best.source != null)
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              'Places data: ${best.source}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ),
        for (var i = 0; i < routes.length; i++) ...[
          if (i > 0) const SizedBox(height: 10),
          _routeCard(context, routes[i], isBest: i == 0),
        ],
      ],
    );
  }

  Widget _routeCard(
    BuildContext context,
    EvacuationRoute r, {
    required bool isBest,
  }) {
    final cs = Theme.of(context).colorScheme;
    final color = _safetyColor(context, r.safetyLevel);
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: isBest ? cs.primary : cs.outlineVariant.withValues(alpha: 0.5),
          width: isBest ? 1.5 : 1,
        ),
      ),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          child: Icon(Icons.route_rounded, color: color),
        ),
        title: Text(
          r.destinationName ?? r.name,
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              [
                if (isBest) 'Recommended',
                if ((r.kind ?? r.category) != null) (r.kind ?? r.category)!,
                if (r.safetyLevel != null) r.safetyLevel!,
                if (r.distanceKm != null)
                  '${r.distanceKm!.toStringAsFixed(1)} km',
                if (r.etaMinutes != null) '${r.etaMinutes} min',
              ].join(' · '),
              style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
            ),
            // Why it is (or is not) safe, then why it was ranked here; the
            // drive time is already in the line above.
            for (final reason in r.safetyReasons)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '• $reason',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: color,
                  ),
                ),
              ),
            for (final reason
                in r.reasons
                    .skip(1)
                    .where(
                      (x) =>
                          !x.startsWith('Route ') &&
                          !x.startsWith('Hazard zones'),
                    ))
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  '• $reason',
                  style: TextStyle(fontSize: 11.5, color: cs.onSurfaceVariant),
                ),
              ),
            if (r.address != null && r.address!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  r.address!,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11.5, color: cs.onSurface),
                ),
              ),
            if (r.phone != null && r.phone!.isNotEmpty)
              GestureDetector(
                onTap: () => launchUrl(Uri(scheme: 'tel', path: r.phone)),
                child: Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    '📞 ${r.phone}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: cs.primary,
                    ),
                  ),
                ),
              ),
          ],
        ),
        isThreeLine: r.reasons.length > 1 || r.safetyReasons.isNotEmpty,
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: () => widget.onSelect(r),
      ),
    );
  }
}

/// Rich, scrollable detail sheet for an OpenStreetMap public emergency facility.
///
/// Displays category, name, address, phone number (with one-tap dial),
/// opening hours, website, distance from user, and a "Get Directions" action.
class _FacilityDetailSheet extends StatelessWidget {
  const _FacilityDetailSheet({
    required this.fac,
    required this.color,
    required this.icon,
    this.userPosition,
    this.onDirections,
  });

  final NearbyContact fac;
  final Color color;
  final IconData icon;
  final LatLng? userPosition;
  final VoidCallback? onDirections;

  double? get _distanceKm {
    if (userPosition == null || fac.lat == null || fac.lng == null) return null;
    final distMeters = Geolocator.distanceBetween(
      userPosition!.latitude,
      userPosition!.longitude,
      fac.lat!,
      fac.lng!,
    );
    return distMeters / 1000.0;
  }

  Future<void> _callPhone(BuildContext context, String phone) async {
    final sanitized = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final uri = Uri.parse('tel:$sanitized');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not dial $phone')));
    }
  }

  Future<void> _openWebsite(BuildContext context, String url) async {
    var raw = url.trim();
    if (!raw.startsWith('http://') && !raw.startsWith('https://')) {
      raw = 'https://$raw';
    }
    final uri = Uri.tryParse(raw);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (context.mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Could not open $url')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final dist = _distanceKm;

    return ConstrainedBox(
      // Sized to its content (short entries stay short), capped at 85%.
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.85,
      ),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                children: [
                  // Header with Category Chip & Live OSM badge
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(icon, color: color, size: 28),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: color.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    fac.category.toUpperCase(),
                                    style: TextStyle(
                                      color: color,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: cs.surfaceContainerHighest,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        Icons.public_rounded,
                                        size: 11,
                                        color: cs.onSurfaceVariant,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        'OpenStreetMap',
                                        style: TextStyle(
                                          color: cs.onSurfaceVariant,
                                          fontSize: 10,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              fac.name.isNotEmpty
                                  ? fac.name
                                  : 'Public Facility',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1),
                  const SizedBox(height: 16),

                  // Address / Place
                  if (fac.place.isNotEmpty)
                    _detailTile(
                      context,
                      icon: Icons.location_on_rounded,
                      label: 'Address / Location',
                      value: fac.place,
                    ),

                  // Distance (if available)
                  if (dist != null)
                    _detailTile(
                      context,
                      icon: Icons.near_me_rounded,
                      label: 'Distance from you',
                      value: '${dist.toStringAsFixed(1)} km away',
                    ),

                  // Phone Number
                  if (fac.phoneNumber.isNotEmpty)
                    _detailTile(
                      context,
                      icon: Icons.phone_rounded,
                      label: 'Contact Number',
                      value: fac.phoneNumber,
                      action: IconButton.filledTonal(
                        icon: const Icon(Icons.call_rounded, size: 18),
                        tooltip: 'Call',
                        onPressed: () => _callPhone(context, fac.phoneNumber),
                      ),
                    ),

                  // Opening Hours
                  if (fac.openingHours != null && fac.openingHours!.isNotEmpty)
                    _detailTile(
                      context,
                      icon: Icons.access_time_rounded,
                      label: 'Opening Hours',
                      value: fac.openingHours!,
                    ),

                  // Website
                  if (fac.website != null && fac.website!.isNotEmpty)
                    _detailTile(
                      context,
                      icon: Icons.language_rounded,
                      label: 'Website',
                      value: fac.website!,
                      action: IconButton.filledTonal(
                        icon: const Icon(Icons.open_in_new_rounded, size: 18),
                        tooltip: 'Visit Website',
                        onPressed: () => _openWebsite(context, fac.website!),
                      ),
                    ),

                  const SizedBox(height: 16),

                  // Get Directions Button
                  if (onDirections != null)
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: onDirections,
                        icon: const Icon(Icons.directions_rounded),
                        label: const Text(
                          'Get Directions',
                          style: TextStyle(fontWeight: FontWeight.w800),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: color,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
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

  Widget _detailTile(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    Widget? action,
  }) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: cs.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 18, color: cs.primary),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

/// A scrollable directory sheet of nearby public facilities grouped by category
/// with horizontal filter chips to easily drill into Shelters, Hospitals,
/// Clinics, Fire Stations, Police, and Pharmacies.
class _FacilityDirectorySheet extends StatefulWidget {
  const _FacilityDirectorySheet({
    required this.facilities,
    required this.userPosition,
    required this.onSelectFacility,
    required this.onRouteFacility,
    required this.facilityColor,
    required this.facilityIcon,
  });

  final List<NearbyContact> facilities;
  final LatLng? userPosition;
  final void Function(NearbyContact) onSelectFacility;
  final void Function(NearbyContact) onRouteFacility;
  final Color Function(String) facilityColor;
  final IconData Function(String) facilityIcon;

  @override
  State<_FacilityDirectorySheet> createState() =>
      _FacilityDirectorySheetState();
}

class _FacilityDirectorySheetState extends State<_FacilityDirectorySheet> {
  String _selectedCategory = 'All';

  List<String> get _categories {
    final cats = <String>{'All'};
    // Custom display order: Shelter first, then Hospital, Clinic, Fire & Rescue, Police, Pharmacy
    const preferredOrder = [
      'Shelter',
      'Hospital',
      'Clinic',
      'Fire & Rescue',
      'Police',
      'Pharmacy',
    ];
    for (final cat in preferredOrder) {
      if (widget.facilities.any(
        (f) => f.category.toLowerCase() == cat.toLowerCase(),
      )) {
        cats.add(cat);
      }
    }
    for (final f in widget.facilities) {
      if (f.category.isNotEmpty && !cats.contains(f.category)) {
        cats.add(f.category);
      }
    }
    return cats.toList();
  }

  List<NearbyContact> get _filteredFacilities {
    if (_selectedCategory == 'All') return widget.facilities;
    return widget.facilities
        .where(
          (f) => f.category.toLowerCase() == _selectedCategory.toLowerCase(),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final categories = _categories;
    final filtered = _filteredFacilities;
    final totalCount = widget.facilities.length;

    return DraggableScrollableSheet(
      // A long list: opens at 60% and can be dragged up to see more.
      initialChildSize: 0.6,
      minChildSize: 0.35,
      maxChildSize: 0.95,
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
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
              child: Row(
                children: [
                  Icon(Icons.medical_services_rounded, color: cs.primary),
                  const SizedBox(width: 8),
                  Text(
                    'Nearby Facilities',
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
                      '$totalCount Found',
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
            const SizedBox(height: 8),
            // Horizontal Category Filter Chips
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: categories.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final cat = categories[index];
                  final isSelected = _selectedCategory == cat;
                  final count = cat == 'All'
                      ? totalCount
                      : (widget.facilities
                            .where(
                              (f) =>
                                  f.category.toLowerCase() == cat.toLowerCase(),
                            )
                            .length);
                  return FilterChip(
                    label: Text('$cat ($count)'),
                    selected: isSelected,
                    onSelected: (_) {
                      setState(() {
                        _selectedCategory = cat;
                      });
                    },
                    selectedColor: cs.primaryContainer,
                    labelStyle: TextStyle(
                      fontSize: 12,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.normal,
                      color: isSelected
                          ? cs.onPrimaryContainer
                          : cs.onSurfaceVariant,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            const Divider(height: 1),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.location_searching_rounded,
                            size: 48,
                            color: cs.onSurfaceVariant.withValues(alpha: 0.4),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            'No facilities found in this category nearby.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: cs.onSurfaceVariant),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      controller: scrollController,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      itemCount: filtered.length,
                      itemBuilder: (context, index) {
                        final fac = filtered[index];
                        final color = widget.facilityColor(fac.category);
                        final icon = widget.facilityIcon(fac.category);

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Card(
                            elevation: 0,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(
                                color: color.withValues(alpha: 0.25),
                              ),
                            ),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: color.withValues(alpha: 0.12),
                                child: Icon(icon, color: color),
                              ),
                              title: Text(
                                fac.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Text(
                                [
                                  fac.category,
                                  if (fac.distanceKm != null)
                                    '${fac.distanceKm!.toStringAsFixed(1)} km away',
                                  if (fac.place.isNotEmpty) fac.place,
                                ].join(' · '),
                                style: TextStyle(
                                  fontSize: 12,
                                  color: cs.onSurfaceVariant,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: fac.lat != null && fac.lng != null
                                  ? IconButton(
                                      icon: Icon(
                                        Icons.directions_rounded,
                                        color: color,
                                      ),
                                      tooltip: 'Get Directions',
                                      onPressed: () {
                                        Navigator.pop(context);
                                        widget.onRouteFacility(fac);
                                      },
                                    )
                                  : null,
                              onTap: () {
                                Navigator.pop(context);
                                widget.onSelectFacility(fac);
                              },
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

/// Slim notice shown when some map layers could not be loaded, instead of
/// silently showing an empty (or sample) layer.
class _DataUnavailableBanner extends StatelessWidget {
  const _DataUnavailableBanner({required this.layers, required this.onRetry});

  final Set<String> layers;
  final VoidCallback onRetry;

  static const _names = {
    'incidents': 'incidents',
    'affectedAreas': 'hazard zones',
    'evacRoutes': 'evacuation routes',
    'facilities': 'nearby facilities',
  };

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final what = layers.map((l) => _names[l] ?? l).join(', ');
    return Material(
      color: cs.errorContainer,
      borderRadius: BorderRadius.circular(12),
      elevation: 2,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
        child: Row(
          children: [
            Icon(Icons.cloud_off_rounded, size: 18, color: cs.onErrorContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Data unavailable: $what',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: cs.onErrorContainer,
                ),
              ),
            ),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }
}
