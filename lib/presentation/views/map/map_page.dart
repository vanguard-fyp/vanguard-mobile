import 'dart:async';
import 'dart:ui' as ui;

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:vanguard_mobile/core/theme/app_colors.dart';
import 'package:vanguard_mobile/core/theme/app_semantic_colors.dart';
import 'package:vanguard_mobile/core/theme/severity_colors.dart';
import 'package:vanguard_mobile/data/model/map/affected_area.dart';
import 'package:vanguard_mobile/data/model/map/evacuation_route.dart';
import 'package:vanguard_mobile/data/model/map/map_focus.dart';
import 'package:vanguard_mobile/data/model/emergency_contact/nearby_contact.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';
import 'package:vanguard_mobile/data/service/map/nominatim_search_service.dart';
import 'package:vanguard_mobile/data/service/map/offline_tile_cache.dart';
import 'package:vanguard_mobile/data/service/map/osrm_routing_service.dart';
import 'package:vanguard_mobile/domain/map/map_data_cubit.dart';
import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/map/affected_area_sheet.dart';
import 'package:vanguard_mobile/presentation/widgets/map/disaster_sheet.dart';
import 'package:vanguard_mobile/core/theme/app_tints.dart';
import 'package:vanguard_mobile/presentation/widgets/map/evacuation_route_sheet.dart';
import 'package:vanguard_mobile/presentation/views/home_page.dart';
import 'package:vanguard_mobile/presentation/widgets/map/layer_toggle_panel.dart';
import 'package:vanguard_mobile/presentation/widgets/utils/ai_text.dart';
import 'package:vanguard_mobile/core/utils/ai_markdown.dart';
import 'package:vanguard_mobile/core/utils/landmass.dart';
import 'package:vanguard_mobile/core/utils/route_hazard.dart';
import 'package:vanguard_mobile/presentation/widgets/map/location_map_actions.dart'
    show openExternalDirections;

enum NavPhase { none, preview, following }

/// [focus] pins locations passed through /map query parameters.
class MapPage extends StatelessWidget {
  const MapPage({super.key, this.focus});

  final MapFocus? focus;

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: mapTheme(context),
      child: MapView(focus: focus),
    );
  }
}

/// Modal sheets capture this theme, so map colours must be set before opening them.
ThemeData mapTheme(BuildContext context) {
  final base = Theme.of(context);
  final palette = HomePalette.of(context);
  return base.copyWith(
    colorScheme: base.colorScheme.copyWith(
      primary: palette.primary,
      onPrimary: Colors.white,
      primaryContainer: palette.disc,
      onPrimaryContainer: palette.discIcon,
      secondaryContainer: palette.disc,
      onSecondaryContainer: palette.discIcon,
      surface: palette.surface,
      onSurface: palette.ink,
      onSurfaceVariant: palette.inkSoft,
      surfaceContainerHighest: palette.background,
      surfaceContainerHigh: palette.background,
      surfaceContainer: palette.background,
      surfaceContainerLow: palette.surface,
      outlineVariant: palette.border,
      error: AppColors.criticalBrick,
    ),
    bottomSheetTheme: base.bottomSheetTheme.copyWith(
      backgroundColor: palette.background,
      modalBackgroundColor: palette.background,
      surfaceTintColor: Colors.transparent,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
    ),
    cardTheme: base.cardTheme.copyWith(
      color: palette.surface,
      elevation: 0,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
    ),
    chipTheme: base.chipTheme.copyWith(
      backgroundColor: palette.surface,
      selectedColor: palette.primary,
      side: BorderSide.none,
      shape: const StadiumBorder(),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: palette.primary,
        foregroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
  );
}

class MapView extends StatefulWidget {
  const MapView({super.key, this.focus});

  final MapFocus? focus;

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

  MapFocus? _pendingFocus;

  bool _offline = OfflineTileCache.isOffline;
  StreamSubscription<List<ConnectivityResult>>? _netSub;
  Position? _currentPosition;

  /// True once a real GPS fix is known (false while showing the default
  /// placeholder position when location is off or denied).
  bool _hasGpsFix = false;
  String? _currentAddress;
  bool _isLoading = true;
  String? _errorMessage;

  List<LatLng> _shelterRoute = const [];
  bool _isRouting = false;
  String? _routeDestName; // e.g. shelter or searched place name
  LatLng? _searchMarker;
  String? _searchMarkerName;
  bool _searching = false;
  StreamSubscription<Position>? _positionStreamSubscription;

  NavPhase _navPhase = NavPhase.none;
  List<RouteResult> _routeCandidates = const [];
  int _selectedRoute = 0;

  /// Hazard zones each candidate passes through (same order as
  /// [_routeCandidates]); empty lists mean the route is clear.
  List<List<HazardZone>> _routeHazards = const [];

  /// The affected area the destination itself lies in, if any.
  HazardZone? _destinationHazard;
  LatLng? _navDestination;
  int _currentStepIndex = 0;

  // Route request timeout guard.
  static const Duration _routeTimeout = Duration(seconds: 12);

  RouteResult? get _activeRoute =>
      (_routeCandidates.isNotEmpty && _selectedRoute < _routeCandidates.length)
      ? _routeCandidates[_selectedRoute]
      : null;

  List<HazardZone> _hazardsFor(int i) =>
      i < _routeHazards.length ? _routeHazards[i] : const [];

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _pendingFocus = widget.focus;
    _netSub = Connectivity().onConnectivityChanged.listen((net) {
      final offline =
          net.isEmpty ||
          (net.length == 1 && net.first == ConnectivityResult.none);
      if (mounted && offline != _offline) setState(() => _offline = offline);
    });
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
    TabBackInterceptor.add(_handleBack);
  }

  /// System back on the map steps out of the current map mode first (search,
  /// then route preview / navigation); otherwise the shell returns to the
  /// previous tab instead of closing the app.
  bool _handleBack() {
    if (!mounted) return false;
    if (_searchFocus.hasFocus) {
      _searchFocus.unfocus();
      return true;
    }
    if (_suggestions.isNotEmpty ||
        _searchMarker != null ||
        _searchController.text.isNotEmpty) {
      _clearSearch();
      return true;
    }
    if (_navPhase != NavPhase.none) {
      _exitNavigation();
      return true;
    }
    return false;
  }

  @override
  void didUpdateWidget(covariant MapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // The kept-alive map can receive a new focus without being recreated
    // (e.g. "View on map" from another incident while the tab is alive).
    if (widget.focus != null && widget.focus != oldWidget.focus) {
      _pendingFocus = widget.focus;
      _applyPendingFocus();
    }
  }

  @override
  void dispose() {
    TabBackInterceptor.remove(_handleBack);
    _netSub?.cancel();
    _positionStreamSubscription?.cancel();
    _searchDebounce?.cancel();
    _fabCollapseTimer?.cancel();
    _searchController.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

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
      // Address lookup is optional; keep the GPS fix if geocoding fails.
    }
  }

  void _moveCamera(LatLng target, double zoom) {
    if (!_mapReady) return;
    _mapController.move(target, zoom);
  }

  /// Pins and centres the requested [MapFocus] once the map exists, reusing
  /// the search-marker machinery (tap the pin to route; clear via search).
  /// Only routes from a real GPS fix, never from the placeholder position.
  void _applyPendingFocus() {
    final focus = _pendingFocus;
    if (focus == null || !_mapReady || !mounted) return;
    _pendingFocus = null;
    // The search box shows the place; the pin keeps the incident's title.
    _searchController.text = focus.searchText;
    setState(() {
      _searchMarker = focus.point;
      _searchMarkerName = focus.name;
      _suggestions = const [];
    });
    _moveCamera(focus.point, 15);
    if (focus.route && _hasGpsFix) {
      _drawRoute(focus.point, destinationName: focus.name);
    }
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
          width: 72,
          height: 72,
          child: const _CurrentLocationDot(),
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

    // Affected-area severity labels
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

    // Public facility markers from Overpass OSM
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
          width: 32,
          height: 32,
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

    // AI evacuation routes — hidden offline: they were planned on live road
    // data that may no longer hold.
    if (!_offline && state.visibleLayers.contains('evacRoutes')) {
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

    if (_shelterRoute.length >= 2) {
      lines.add(
        Polyline(
          points: _shelterRoute,
          // Red when the chosen route runs through a disaster area.
          color: _hazardsFor(_selectedRoute).isNotEmpty
              ? Theme.of(context).colorScheme.error
              : Theme.of(context).colorScheme.primary,
          strokeWidth: 5,
        ),
      );
    }

    return lines;
  }

  void _onMapTap(MapDataState state, LatLng latlng) {
    if (!_offline && state.visibleLayers.contains('evacRoutes')) {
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
      if (distance.as(LengthUnit.Meter, point, line[i]) <= thresholdMeters ||
          distance.as(LengthUnit.Meter, point, line[i + 1]) <=
              thresholdMeters ||
          distance.as(LengthUnit.Meter, point, segMid) <= thresholdMeters) {
        return true;
      }
    }
    return false;
  }

  void _onAffectedAreaTapped(AffectedArea area) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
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

  /// Use road directions for AI destinations; fall back to supplied geometry only without
  /// GPS.
  void _followEvacRoute(EvacuationRoute route) {
    final pts = route.points
        .map((p) => LatLng(p.lat, p.lng))
        .toList(growable: false);
    if (pts.isEmpty) return;
    // Its saved geometry may be out of date too: no offline navigation.
    if (_blockRoutingOffline()) return;

    final destination = pts.last;
    final destName = route.destinationName ?? route.name;

    // Preferred path: fetch a real OSRM road route from the citizen's current
    // location to the recommended destination and draw it highlighted blue.
    if (_currentPosition != null) {
      _drawRoute(destination, destinationName: destName);
      return;
    }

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
          // Shown in the one-line turn banner: plain text only.
          instruction: (route.recommendation?.isNotEmpty ?? false)
              ? AiMarkdown.plain(route.recommendation!)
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
      _routeHazards = const [];
      _destinationHazard = null;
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

  /// Open the planner immediately; each prefetched plan has its own loading state.
  void _openEvacuationRoutePlanner(MapDataState state) {
    // Ensure the layer is visible so the chosen route is actually drawn.
    // The planner and its routes need the server and live road data.
    if (_blockRoutingOffline()) return;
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
      builder: (sheetCtx) => EvacRoutePlannerSheet(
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
    String ago(DateTime t) {
      final d = DateTime.now().difference(t);
      if (d.inMinutes < 60) return '${d.inMinutes.clamp(1, 59)} min ago';
      if (d.inHours < 24) return '${d.inHours} h ago';
      return '${d.inDays} d ago';
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) => DisasterSheet(
        hazard: incident.type,
        title: incident.title.isNotEmpty ? incident.title : 'Incident',
        severity: incident.severity,
        tag: incident.status,
        description: incident.description,
        facts: [
          (
            icon: Icons.people_alt_rounded,
            value: incident.affectedPopulation?.toString() ?? '—',
            label: 'People affected',
          ),
          (
            icon: Icons.auto_awesome_rounded,
            value: incident.aiPriorityScore == null
                ? '—'
                : '${incident.aiPriorityScore}/100',
            label: 'AI priority',
          ),
          (
            icon: Icons.schedule_rounded,
            value: ago(incident.timestamp),
            label: 'Reported',
          ),
        ],
        actionLabel: 'View full details',
        actionIcon: Icons.open_in_new_rounded,
        onAction: () {
          Navigator.pop(sheetContext);
          context.push('/incidents/${incident.id}');
        },
      ),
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

  /// Block offline directions: stale plans or straight lines may cross unsafe roads.
  bool _blockRoutingOffline() {
    if (!_offline) return false;
    if (_navPhase == NavPhase.preview) _exitNavigation();
    setState(() => _isRouting = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            "You're offline, so directions can't be worked out right now. "
            'The map still shows saved areas and places — check the way '
            'yourself, and call 999 if you need help.',
          ),
          duration: Duration(seconds: 5),
        ),
      );
    return true;
  }

  Future<void> _drawRoute(LatLng destination, {String? destinationName}) async {
    if (_currentPosition == null) return;
    if (_blockRoutingOffline()) return;

    final origin = LatLng(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
    );

    // No road joins Peninsular Malaysia and Borneo: say so instead of asking
    // the router (which fails) and drawing a guide line across the sea.
    if (separatedBySea(origin, destination)) {
      _showNoRoadRoute(
        'No road connects ${landmassName(landmassOf(origin))} and '
        '${landmassName(landmassOf(destination))}, so driving directions '
        "aren't available. The location is pinned on the map.",
        destination,
        offerGoogleMaps: false,
      );
      return;
    }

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
        final allZones = _hazardZones();
        final zones = avoidableZones(allZones, origin, destination);
        var candidates = results.where((r) => r.points.length >= 2).toList();

        // The best road goes through a disaster area: ask for detours that
        // pass beside each zone it crosses, on both sides.
        final crossedByBest = zonesCrossed(candidates.first.points, zones);
        if (crossedByBest.isNotEmpty &&
            candidates.every((r) => zonesCrossed(r.points, zones).isNotEmpty)) {
          final detours = await Future.wait([
            for (final z in crossedByBest.take(2))
              for (final via in detourWaypoints(z, origin, destination))
                _routing
                    .routes(
                      origin: origin,
                      destination: destination,
                      via: [via],
                      timeout: _routeTimeout,
                    )
                    .catchError((_) => const <RouteResult>[]),
          ]);
          if (!mounted) return;
          candidates = [
            ...candidates,
            for (final d in detours)
              if (d.isNotEmpty && d.first.points.length >= 2) d.first,
          ];
        }

        // Clear routes first (fastest first), then the least-exposed ones.
        final scored =
            [
              for (final r in candidates)
                (route: r, crossed: zonesCrossed(r.points, zones)),
            ]..sort((a, b) {
              final e = exposure(a.crossed).compareTo(exposure(b.crossed));
              return e != 0
                  ? e
                  : a.route.durationSeconds.compareTo(b.route.durationSeconds);
            });
        final top = scored.take(3).toList();

        setState(() {
          _routeCandidates = [for (final s in top) s.route];
          _routeHazards = [for (final s in top) s.crossed];
          _destinationHazard = allZones
              .where((z) => z.contains(destination))
              .firstOrNull;
          _selectedRoute = 0;
          _shelterRoute = top.first.route.points;
          _isRouting = false;
          _navPhase = NavPhase.preview;
        });
        _fitBoundsForRoute(top.first.route.points);
        if (top.first.crossed.isNotEmpty) {
          ScaffoldMessenger.of(context)
            ..hideCurrentSnackBar()
            ..showSnackBar(
              SnackBar(
                content: Text(
                  'No road avoids ${top.first.crossed.map((z) => z.name).join(', ')}. '
                  'Avoid travelling if you can and follow official instructions.',
                ),
                duration: const Duration(seconds: 6),
              ),
            );
        }
      } else {
        _routeFallback(origin, destination, 'No road route was found');
      }
    } on TimeoutException {
      if (!mounted) return;
      _routeFallback(origin, destination, 'Routing timed out');
    } catch (_) {
      if (!mounted) return;
      _routeFallback(origin, destination, "Directions couldn't be loaded");
    }
  }

  /// Buffer kept around a serious incident that has no mapped area.
  static const double _incidentBufferMeters = 500;

  /// Everything a route should keep out of, whether or not that map layer is
  /// switched on: mapped affected areas, plus a buffer around Critical / High
  /// incidents that are still open and not already inside a mapped area.
  List<HazardZone> _hazardZones() {
    final state = context.read<MapDataCubit>().state;
    final zones = <HazardZone>[
      for (final a in state.affectedAreas)
        if (a.polygon.length >= 3)
          HazardZone(
            id: a.id,
            name: a.name.isNotEmpty ? a.name : '${a.disasterType} area',
            severity: a.severity,
            polygon: [for (final p in a.polygon) LatLng(p.lat, p.lng)],
          )
        else if (a.isCircle && a.radiusMeters != null)
          HazardZone(
            id: a.id,
            name: a.name.isNotEmpty ? a.name : '${a.disasterType} area',
            severity: a.severity,
            center: LatLng(a.centerLat!, a.centerLng!),
            radiusMeters: a.radiusMeters,
          ),
    ];
    for (final i in state.activeIncidents) {
      if (i.lat == null || i.lng == null) continue;
      final serious = const {
        'critical',
        'high',
      }.contains(i.severity.toLowerCase());
      final open = !const {
        'resolved',
        'rejected',
        'closed',
      }.contains(i.status.toLowerCase());
      final at = LatLng(i.lat!, i.lng!);
      if (!serious || !open || zones.any((z) => z.contains(at))) continue;
      zones.add(
        HazardZone(
          id: i.id,
          name: i.title.isNotEmpty ? i.title : '${i.type} incident',
          severity: i.severity,
          center: at,
          radiusMeters: _incidentBufferMeters,
        ),
      );
    }
    return zones;
  }

  /// Longest gap a straight guide line may cover when road routing fails.
  /// Beyond a short walk a straight line can cross rivers, sea or unsafe
  /// ground, so it is not shown as directions.
  static const double _maxStraightGuideMeters = 2000;

  /// When road routing fails: a short direct guide for the last stretch only;
  /// otherwise no line, a clear message, and a Google Maps hand-off.
  void _routeFallback(LatLng origin, LatLng destination, String reason) {
    final meters = const Distance().as(LengthUnit.Meter, origin, destination);
    if (meters <= _maxStraightGuideMeters) {
      _drawStraightGuide(origin, destination);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              '$reason — showing a direct guide line. Watch for obstacles.',
            ),
            duration: const Duration(seconds: 4),
          ),
        );
      return;
    }
    _showNoRoadRoute(
      '$reason to this place. The location is pinned on the map.',
      destination,
    );
  }

  /// Leaves the destination pinned without any route line and explains why.
  void _showNoRoadRoute(
    String message,
    LatLng destination, {
    bool offerGoogleMaps = true,
  }) {
    if (_navPhase != NavPhase.none) _exitNavigation();
    setState(() => _isRouting = false);
    _moveCamera(destination, 12);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 6),
          action: offerGoogleMaps
              ? SnackBarAction(
                  label: 'Google Maps',
                  onPressed: () => openExternalDirections(
                    destination.latitude,
                    destination.longitude,
                  ),
                )
              : null,
        ),
      );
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
      _routeHazards = const [];
      _destinationHazard = null;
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

    if (_currentStepIndex < route.steps.length) {
      final step = route.steps[_currentStepIndex];
      final d = distance.as(LengthUnit.Meter, here, step.location);
      if (d < 30 && _currentStepIndex < route.steps.length - 1) {
        setState(() => _currentStepIndex++);
      }
    }

    _moveCamera(here, 17);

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
      _routeHazards = [
        zonesCrossed(
          points,
          avoidableZones(_hazardZones(), origin, destination),
        ),
      ];
      _destinationHazard = _hazardZones()
          .where((z) => z.contains(destination))
          .firstOrNull;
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
    if (_currentPosition != null) {
      _drawRoute(s.location, destinationName: s.primary);
    }
  }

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

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required for AutomaticKeepAliveClientMixin
    final cs = Theme.of(context).colorScheme;

    if (_isLoading || (_currentPosition == null && _errorMessage == null)) {
      return _MapStatus(
        icon: Icons.my_location_rounded,
        title: _isLoading ? 'Finding your location…' : 'Loading the map…',
        message:
            'The map centres on you so nearby shelters and hazards '
            'show first.',
        busy: true,
      );
    }

    if (_errorMessage != null) {
      return _MapStatus(
        icon: Icons.location_off_rounded,
        title: 'Location needed',
        message: _errorMessage!,
        actions: [
          FilledButton.icon(
            onPressed: () {
              setState(() {
                _isLoading = true;
                _errorMessage = null;
              });
              _initializeLocation();
            },
            icon: const Icon(Icons.refresh_rounded),
            label: const Text(
              'Try again',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            style: FilledButton.styleFrom(
              minimumSize: const Size(double.infinity, 52),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: TextButton(
                  onPressed: () => Geolocator.openLocationSettings(),
                  child: const Text('Location settings'),
                ),
              ),
              Expanded(
                child: TextButton(
                  onPressed: () => Geolocator.openAppSettings(),
                  child: const Text('App settings'),
                ),
              ),
            ],
          ),
        ],
      );
    }

    final initialPosition = LatLng(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
    );

    final palette = HomePalette.of(context);

    return Scaffold(
      backgroundColor: palette.background,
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
                  onMapReady: () {
                    _mapReady = true;
                    WidgetsBinding.instance.addPostFrameCallback(
                      (_) => _applyPendingFocus(),
                    );
                  },
                  onTap: (_, latlng) => _onMapTap(state, latlng),
                ),
                children: [
                  TileLayer(
                    urlTemplate:
                        'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                    userAgentPackageName: 'com.vanguard.mobile',
                    maxZoom: 19,
                    // Tiles seen online are kept on the phone and drawn
                    // offline; unseen areas stay blank instead of erroring.
                    tileProvider: NetworkTileProvider(
                      cachingProvider: OfflineTileCache.instance,
                      silenceExceptions: true,
                    ),
                  ),
                  PolygonLayer(polygons: _buildAffectedPolygons(state)),
                  CircleLayer(circles: _buildAffectedCircles(state)),
                  PolylineLayer(polylines: _buildPolylines(state)),
                  MarkerLayer(markers: _buildMarkers(state)),
                  const RichAttributionWidget(
                    attributions: [
                      TextSourceAttribution('© OpenStreetMap contributors'),
                    ],
                  ),
                ],
              ),

              if (_navPhase == NavPhase.none) ...[
                Positioned(
                  top: 0,
                  left: 16,
                  right: 16,
                  child: SafeArea(
                    bottom: false,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              children: [
                                _buildSearchBar(cs),
                                if (state.unavailable.isNotEmpty) ...[
                                  const SizedBox(height: 8),
                                  _DataUnavailableBanner(
                                    layers: state.unavailable,
                                    onRetry: _refreshMapData,
                                  ),
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _RoundMapButton(
                            tooltip: 'Refresh map data',
                            icon: Icons.refresh_rounded,
                            busy: state.isLoading,
                            onPressed: state.isLoading ? null : _refreshMapData,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 16,
                  bottom: 20,
                  child: SafeArea(
                    top: false,
                    child: _RoundMapButton(
                      tooltip: 'Go to another page',
                      icon: Icons.apps_rounded,
                      onPressed: _openMapNav,
                    ),
                  ),
                ),
              ],

              if (_navPhase == NavPhase.preview)
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 20,
                  child: _buildPreviewPanel(cs),
                ),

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
                        color: palette.surface,
                        foreground: palette.discIcon,
                        icon: Icons.medical_services_rounded,
                        label: 'Facilities',
                        onPressed: () => _openFacilityDirectory(state),
                      ),
                      const SizedBox(height: 10),
                      _RoundMapButton(
                        tooltip: 'Map layers',
                        icon: Icons.layers_rounded,
                        onPressed: _openLayerPanel,
                      ),
                      const SizedBox(height: 10),
                      _RoundMapButton(
                        tooltip: 'Go to my location',
                        icon: Icons.my_location_rounded,
                        onPressed: _goToCurrentLocation,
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
          shadowColor: Colors.black.withValues(alpha: 0.25),
          borderRadius: BorderRadius.circular(16),
          color: cs.surface,
          child: TextField(
            controller: _searchController,
            focusNode: _searchFocus,
            textInputAction: TextInputAction.search,
            onChanged: _onSearchChanged,
            onSubmitted: _submitSearch,
            onTap: () => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search a place or address',
              hintStyle: TextStyle(color: cs.onSurfaceVariant),
              prefixIconColor: cs.onPrimaryContainer,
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
                borderRadius: BorderRadius.circular(16),
                borderSide: BorderSide.none,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              filled: true,
              fillColor: cs.surface,
            ),
          ),
        ),

        // Autocomplete suggestions dropdown
        if (showSuggestions) ...[
          const SizedBox(height: 6),
          Material(
            elevation: 4,
            shadowColor: Colors.black.withValues(alpha: 0.25),
            borderRadius: BorderRadius.circular(16),
            color: cs.surface,
            clipBehavior: Clip.antiAlias,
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
                      color: cs.onPrimaryContainer,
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
              color: cs.surface.withValues(alpha: 0.95),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.my_location_rounded,
                  size: 14,
                  color: cs.onPrimaryContainer,
                ),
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

  Widget _buildPreviewPanel(ColorScheme cs) {
    final route = _activeRoute;
    if (route == null) return const SizedBox.shrink();

    return Material(
      elevation: 6,
      shadowColor: Colors.black.withValues(alpha: 0.3),
      borderRadius: BorderRadius.circular(24),
      color: cs.surface,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: cs.primaryContainer,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.place_rounded,
                    color: cs.onPrimaryContainer,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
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
                    color: cs.onSurface,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  '${route.distanceLabel} · arrive ${route.arrivalLabel}',
                  style: TextStyle(fontSize: 13, color: cs.onSurfaceVariant),
                ),
              ],
            ),
            _buildRouteSafetyNote(cs),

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
                    final risky = _hazardsFor(i).isNotEmpty;
                    return ChoiceChip(
                      avatar: risky
                          ? Icon(
                              Icons.warning_amber_rounded,
                              size: 16,
                              color: selected ? Colors.white : cs.error,
                            )
                          : null,
                      label: Text(
                        risky
                            ? 'Through hazard · ${r.etaLabel}'
                            : i == 0
                            ? 'Safest · ${r.etaLabel}'
                            : 'Alt · ${r.etaLabel}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: selected ? Colors.white : cs.onSurface,
                        ),
                      ),
                      selected: selected,
                      showCheckmark: false,
                      selectedColor: cs.primary,
                      backgroundColor: cs.primaryContainer,
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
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
                  foregroundColor: Colors.white,
                  minimumSize: const Size(double.infinity, 52),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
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

  /// Says whether the selected route keeps out of disaster areas, so a
  /// route through one is never presented as a normal one.
  Widget _buildRouteSafetyNote(ColorScheme cs) {
    final crossed = _hazardsFor(_selectedRoute);
    final dest = _destinationHazard;
    if (crossed.isEmpty &&
        dest == null &&
        (_routeHazards.isEmpty || _hazardZones().isEmpty)) {
      return const SizedBox.shrink();
    }

    final (IconData icon, Color fg, Color bg, String text) = crossed.isNotEmpty
        ? (
            Icons.warning_amber_rounded,
            cs.onErrorContainer,
            cs.errorContainer,
            'Passes through ${crossed.map((z) => '${z.name} (${z.severity})').join(', ')}. '
                '${_routeHazards.any((h) => h.isEmpty) ? 'Pick a route marked Safest instead.' : 'No road around it was found — avoid travelling if you can and follow official instructions.'}',
          )
        : dest != null
        ? (
            Icons.info_outline_rounded,
            cs.onTertiaryContainer,
            cs.tertiaryContainer,
            'Your destination is inside ${dest.name}. The route avoids other affected areas on the way.',
          )
        : (
            Icons.verified_user_outlined,
            cs.onPrimaryContainer,
            cs.primaryContainer,
            'Avoids the disaster areas shown on the map.',
          );

    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                style: TextStyle(fontSize: 12.5, height: 1.35, color: fg),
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
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: HomePalette.of(context).hero,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.25),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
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
      shadowColor: Colors.black.withValues(alpha: 0.3),
      borderRadius: BorderRadius.circular(20),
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
                      color: cs.onSurface,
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
            FilledButton.icon(
              onPressed: _exitNavigation,
              icon: const Icon(Icons.close_rounded, size: 18),
              label: const Text(
                'Exit',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.criticalBrick.withValues(
                  alpha: 0.12,
                ),
                foregroundColor: AppColors.criticalBrick,
                minimumSize: const Size(0, 44),
                shape: const StadiumBorder(),
              ),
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

    canvas.drawCircle(center, r, paint);

    final path = ui.Path()
      ..moveTo(w / 2 - r * 0.55, r * 1.35)
      ..lineTo(w / 2, size.height)
      ..lineTo(w / 2 + r * 0.55, r * 1.35)
      ..close();
    canvas.drawPath(path, paint);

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

/// A quiet facility marker: a small white disc with the category icon in
/// its legend colour. Kept light so incidents and "you are here" stand out;
/// the category name is in the sheet that opens on tap.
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
    return Semantics(
      button: true,
      label: label,
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(
              color: color.withValues(alpha: 0.55),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.18),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Icon(icon, size: 16, color: color),
        ),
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
        elevation: 3,
        shape: const CircleBorder(),
        tooltip: label,
        child: iconWidget,
      );
    }

    return FloatingActionButton.extended(
      heroTag: heroTag,
      onPressed: onPressed,
      backgroundColor: color,
      foregroundColor: foreground,
      elevation: 3,
      shape: const StadiumBorder(),
      icon: iconWidget,
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
    );
  }
}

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

/// "You are here": a bright blue dot with a white rim and a soft pulsing
/// halo, so it stands out from every other marker on the map.
class _CurrentLocationDot extends StatefulWidget {
  const _CurrentLocationDot();

  @override
  State<_CurrentLocationDot> createState() => _CurrentLocationDotState();
}

class _CurrentLocationDotState extends State<_CurrentLocationDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  )..repeat();

  static const _blue = Color(0xFF2F6FED);

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _pulse,
        builder: (context, _) {
          final t = Curves.easeOut.transform(_pulse.value);
          return Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 24 + 48 * t,
                height: 24 + 48 * t,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _blue.withValues(alpha: 0.28 * (1 - t)),
                ),
              ),
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _blue.withValues(alpha: 0.18),
                ),
              ),
              Container(
                width: 20,
                height: 20,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: _blue,
                  border: Border.all(color: Colors.white, width: 3),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.3),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Cache each need's plan for the sheet lifetime to avoid repeating AI analysis.
class EvacRoutePlannerSheet extends StatefulWidget {
  const EvacRoutePlannerSheet({
    super.key,
    required this.loadPlan,
    required this.onSelect,
    required this.onNoRoute,
  });

  final Future<List<EvacuationRoute>> Function(String need, bool forceRefresh)
  loadPlan;
  final void Function(EvacuationRoute) onSelect;

  final VoidCallback onNoRoute;

  @override
  State<EvacRoutePlannerSheet> createState() => EvacRoutePlannerSheetState();
}

class EvacRoutePlannerSheetState extends State<EvacRoutePlannerSheet> {
  static const _needs = [
    ('shelter', 'Safe shelter', Icons.night_shelter_rounded),
    ('medical', 'Medical help', Icons.local_hospital_rounded),
    ('medicine', 'Medicine', Icons.medication_rounded),
  ];

  String _need = 'shelter';
  final Map<String, Future<List<EvacuationRoute>>> _plans = {};

  /// Tabs whose plan has finished (result or error). Each tab shows its own
  /// result as soon as it is ready instead of waiting for all three.
  final Set<String> _done = {};

  /// Live loading feedback so a long AI analysis never looks frozen.
  static const _stages = [
    'Locating nearby safe places…',
    'Checking flood zones and road hazards…',
    'Comparing the safest routes…',
    'Asking the AI for its recommendation…',
  ];
  Timer? _ticker;
  final Stopwatch _elapsed = Stopwatch();

  void _startTicker() {
    _ticker ??= Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_done.length >= _needs.length) {
        _ticker?.cancel();
        _ticker = null;
      } else if (!_done.contains(_need)) {
        setState(() {});
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _elapsed.start();
    _startTicker();
    // Work out every tab up front, in parallel (the cubit shares any request
    // already running from the background prefetch).
    for (final (key, _, _) in _needs) {
      _plan(key);
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  Future<List<EvacuationRoute>> _plan(String need, {bool force = false}) {
    if (force || !_plans.containsKey(need)) {
      _done.remove(need);
      if (force) {
        _elapsed
          ..reset()
          ..start();
        _startTicker();
      }
      final future = widget
          .loadPlan(need, force)
          .then(
            (routes) => routes
                .where((r) => r.safetyLevel?.toLowerCase().trim() != 'avoid')
                .toList(),
          );
      _plans[need] = future;
      future.then((_) {}, onError: (_) {}).whenComplete(() {
        // Ignore a superseded request (a forced refresh replaced it).
        if (mounted && identical(_plans[need], future)) {
          setState(() => _done.add(need));
          if (_done.length >= _needs.length) {
            _ticker?.cancel();
            _ticker = null;
          }
        }
      });
    }
    return _plans[need]!;
  }

  Color _safetyColor(BuildContext context, String? level) =>
      switch (level?.toLowerCase().trim()) {
        'safe' => AppTint.of(context, AppTone.aid).ink,
        'avoid' => AppColors.criticalBrick,
        _ => AppTint.of(context, AppTone.caution).ink,
      };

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
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.auto_awesome_rounded,
                      size: 18,
                      color: cs.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Where should I go?',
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
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
              child: Row(
                children: [
                  for (final (key, label, icon) in _needs) ...[
                    ChoiceChip(
                      avatar: _done.contains(key)
                          ? Icon(
                              icon,
                              size: 16,
                              color: _need == key
                                  ? Colors.white
                                  : cs.onPrimaryContainer,
                            )
                          : SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: _need == key
                                    ? Colors.white
                                    : cs.onPrimaryContainer,
                              ),
                            ),
                      label: Text(label),
                      labelStyle: TextStyle(
                        fontWeight: FontWeight.w700,
                        color: _need == key ? Colors.white : cs.onSurface,
                      ),
                      selected: _need == key,
                      showCheckmark: false,
                      selectedColor: cs.primary,
                      backgroundColor: cs.surface,
                      side: BorderSide.none,
                      shape: const StadiumBorder(),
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
                      return _preparing(context);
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

  /// Loading state for the selected tab: an animated bar, a stage message
  /// that advances every few seconds and an elapsed timer, so the user can
  /// see the analysis is still working. Other tabs keep loading meanwhile.
  Widget _preparing(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final secs = _elapsed.elapsed.inSeconds;
    final stage = _stages[(secs ~/ 4).clamp(0, _stages.length - 1)];
    final readyOthers = _needs
        .where((n) => n.$1 != _need && _done.contains(n.$1))
        .map((n) => n.$2)
        .toList();
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 8, 24, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              minHeight: 4,
              color: cs.primary,
              backgroundColor: cs.primaryContainer,
            ),
          ),
          const SizedBox(height: 16),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 300),
            child: Text(
              stage,
              key: ValueKey(stage),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: cs.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            secs < 20
                ? 'AI is analysing live conditions · ${secs}s'
                : 'Still working, this can take up to a minute · ${secs}s',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
          ),
          if (readyOthers.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              '${readyOthers.join(' and ')} ready, tap above to view.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: cs.primary,
              ),
            ),
          ],
          const SizedBox(height: 16),
          for (var i = 0; i < 2; i++) _skeletonCard(context),
        ],
      ),
    );
  }

  /// Placeholder card shaped like a route result while loading.
  Widget _skeletonCard(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final block = cs.onSurfaceVariant.withValues(alpha: 0.12);
    Widget bar(double w, double h) => Container(
      width: w,
      height: h,
      decoration: BoxDecoration(
        color: block,
        borderRadius: BorderRadius.circular(6),
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: block, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                bar(double.infinity, 12),
                const SizedBox(height: 8),
                bar(120, 10),
              ],
            ),
          ),
        ],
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
              color: cs.primaryContainer,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.lightbulb_rounded,
                  size: 18,
                  color: cs.onPrimaryContainer,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: AiText(
                    best.recommendation!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurface,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        for (var i = 0; i < routes.length; i++) ...[
          if (i > 0) const SizedBox(height: 8),
          _routeCard(context, routes[i], isBest: i == 0),
        ],
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 0),
          child: Text(
            [
              'Ranked by travel time and hazards on the way',
              if (best.source != null) 'Places: ${best.source}',
            ].join(' · '),
            style: theme.textTheme.labelSmall?.copyWith(
              color: cs.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  Widget _routeCard(
    BuildContext context,
    EvacuationRoute r, {
    required bool isBest,
  }) {
    final palette = HomePalette.of(context);
    final color = _safetyColor(context, r.safetyLevel);
    final needIcon = _needs
        .firstWhere((n) => n.$1 == _need, orElse: () => _needs.first)
        .$3;
    // One safety line and at most one caveat, so each card stays ~3 lines.
    final safetyNote = r.safetyReasons.isNotEmpty
        ? r.safetyReasons.first
        : null;
    // "Community hall: check it is…" repeats the place type shown above;
    // drop that prefix so the part that matters fits on one line.
    final rawCaveat = r.reasons
        .skip(1)
        .where((x) => !x.startsWith('Route ') && !x.startsWith('Hazard zones'))
        .firstOrNull
        ?.replaceFirst(RegExp(r'^[^:]{1,30}:\s*'), '');
    final caveat = (rawCaveat == null || rawCaveat.isEmpty)
        ? null
        : rawCaveat[0].toUpperCase() + rawCaveat.substring(1);
    final meta = [
      if (r.distanceKm != null) '${r.distanceKm!.toStringAsFixed(1)} km',
      if ((r.kind ?? r.category) != null) (r.kind ?? r.category)!,
    ].join(' · ');

    Widget note(IconData icon, String text, Color c, {bool strong = false}) =>
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            children: [
              Icon(icon, size: 13, color: c),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: c,
                    fontWeight: strong ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        );

    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(16),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => widget.onSelect(r),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isBest
                  ? palette.discIcon.withValues(alpha: 0.5)
                  : palette.border,
              width: isBest ? 1.4 : 1,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: palette.disc,
                  shape: BoxShape.circle,
                ),
                child: Icon(needIcon, size: 18, color: palette.discIcon),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            r.destinationName ?? r.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: palette.ink,
                            ),
                          ),
                        ),
                        if (isBest) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: palette.primary,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'Best',
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Row(
                      children: [
                        if (r.etaMinutes != null) ...[
                          Text(
                            '${r.etaMinutes} min',
                            style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800,
                              color: palette.ink,
                            ),
                          ),
                          if (meta.isNotEmpty) const SizedBox(width: 6),
                        ],
                        Expanded(
                          child: Text(
                            meta,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: palette.inkSoft,
                            ),
                          ),
                        ),
                        if (r.safetyLevel != null)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              r.safetyLevel!,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: color,
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (safetyNote != null)
                      note(
                        Icons.shield_outlined,
                        safetyNote,
                        color,
                        strong: true,
                      ),
                    if (caveat != null)
                      note(Icons.info_outline_rounded, caveat, palette.inkSoft),
                    // Address only on the top pick; tapping any card shows its route.
                    if (isBest && r.address != null && r.address!.isNotEmpty)
                      note(Icons.place_outlined, r.address!, palette.inkSoft),
                  ],
                ),
              ),
              Column(
                children: [
                  if (r.phone != null && r.phone!.isNotEmpty)
                    IconButton(
                      tooltip: 'Call ${r.phone}',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(
                        Icons.call_rounded,
                        size: 18,
                        color: palette.discIcon,
                      ),
                      onPressed: () =>
                          launchUrl(Uri(scheme: 'tel', path: r.phone)),
                    )
                  else
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Icon(
                        Icons.chevron_right_rounded,
                        color: palette.inkSoft,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Facility details come from OpenStreetMap; directions use the selected location.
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

                  if (fac.place.isNotEmpty)
                    _detailTile(
                      context,
                      icon: Icons.location_on_rounded,
                      label: 'Address / Location',
                      value: fac.place,
                    ),

                  if (dist != null)
                    _detailTile(
                      context,
                      icon: Icons.near_me_rounded,
                      label: 'Distance from you',
                      value: '${dist.toStringAsFixed(1)} km away',
                    ),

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

                  if (fac.openingHours != null && fac.openingHours!.isNotEmpty)
                    _detailTile(
                      context,
                      icon: Icons.access_time_rounded,
                      label: 'Opening Hours',
                      value: fac.openingHours!,
                    ),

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
    final palette = HomePalette.of(context);
    final what = layers.map((l) => _names[l] ?? l).join(', ');
    return Material(
      color: palette.surface,
      borderRadius: BorderRadius.circular(16),
      elevation: 3,
      shadowColor: Colors.black.withValues(alpha: 0.2),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 4, 6),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: AppColors.criticalBrick.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.cloud_off_rounded,
                size: 16,
                color: AppColors.criticalBrick,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Couldn’t update $what. Retained data may be out of date.',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: palette.ink,
                ),
              ),
            ),
            TextButton(
              onPressed: onRetry,
              style: TextButton.styleFrom(foregroundColor: palette.discIcon),
              child: const Text(
                'Retry',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Round white map control with a light-blue icon (layers, my location,
/// refresh, page menu), matching the app's floating buttons.
class _RoundMapButton extends StatelessWidget {
  const _RoundMapButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.busy = false,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Tooltip(
      message: tooltip,
      child: Material(
        color: palette.surface,
        elevation: 3,
        shadowColor: Colors.black.withValues(alpha: 0.25),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox.square(
            dimension: 48,
            child: busy
                ? Padding(
                    padding: const EdgeInsets.all(14),
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: palette.discIcon,
                    ),
                  )
                : Icon(icon, size: 22, color: palette.discIcon),
          ),
        ),
      ),
    );
  }
}

class _MapStatus extends StatelessWidget {
  const _MapStatus({
    required this.icon,
    required this.title,
    required this.message,
    this.busy = false,
    this.actions = const [],
  });

  final IconData icon;
  final String title;
  final String message;
  final bool busy;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: 88,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      if (busy)
                        SizedBox.expand(
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            color: palette.discIcon,
                            backgroundColor: palette.disc,
                          ),
                        ),
                      Container(
                        width: 72,
                        height: 72,
                        decoration: BoxDecoration(
                          color: palette.disc,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(icon, size: 32, color: palette.discIcon),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: palette.ink,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13.5,
                    height: 1.4,
                    color: palette.inkSoft,
                  ),
                ),
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: 22),
                  ...actions,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
