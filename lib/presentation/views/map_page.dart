import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:flutter_polyline_points/flutter_polyline_points.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'package:vanguard_mobile/core/theme/app_semantic_colors.dart';
import 'package:vanguard_mobile/core/theme/severity_colors.dart';
import 'package:vanguard_mobile/data/model/affected_area.dart';
import 'package:vanguard_mobile/data/model/evacuation_route.dart';
import 'package:vanguard_mobile/data/model/local_incident.dart';
import 'package:vanguard_mobile/data/model/map_poi.dart';
import 'package:vanguard_mobile/domain/map/map_data_cubit.dart';
import 'package:vanguard_mobile/presentation/widgets/home/home_palette.dart';
import 'package:vanguard_mobile/presentation/widgets/map/affected_area_sheet.dart';
import 'package:vanguard_mobile/presentation/widgets/map/evacuation_route_sheet.dart';
import 'package:vanguard_mobile/presentation/widgets/map/layer_toggle_panel.dart';
import 'package:vanguard_mobile/presentation/widgets/map/poi_bottom_sheet.dart';

/// Public entry point for the Map tab.
///
/// Provides a [MapDataCubit] so the page works standalone. Once the cubit is
/// registered globally in `main.dart` (Group 13) this local provider can be
/// removed in favour of the ancestor provider.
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
  final Completer<GoogleMapController> _controller = Completer();
  GoogleMapController? _mapController;
  Position? _currentPosition;
  String? _currentAddress;
  bool _isLoading = true;
  String? _errorMessage;

  final Set<Marker> _markers = {};
  final Set<Polyline> _polylines = {};
  StreamSubscription<Position>? _positionStreamSubscription;

  // Route request timeout guard (Req 2 — Shelter routing).
  static const Duration _routeTimeout = Duration(seconds: 10);

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    // Load POIs and active incidents as soon as the page mounts.
    context.read<MapDataCubit>().loadMapData();
    _initializeLocation();
  }

  @override
  void dispose() {
    _positionStreamSubscription?.cancel();
    _mapController?.dispose();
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

    // Fallback default coordinates (Shah Alam / Klang Valley) if GPS is offline or unpermitted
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
        _addCurrentLocationMarker();
      });

      _getAddressFromCoordinates();

      _mapController?.animateCamera(
        CameraUpdate.newLatLngZoom(
          LatLng(position.latitude, position.longitude),
          14,
        ),
      );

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
              setState(() {
                _currentPosition = position;
                _addCurrentLocationMarker();
              });
              _getAddressFromCoordinates();
            });
  }

  void _addCurrentLocationMarker() {
    if (_currentPosition == null) return;

    final marker = Marker(
      markerId: const MarkerId('current_location'),
      position: LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
      icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
      infoWindow: const InfoWindow(
        title: 'Your Location',
        snippet: 'You are here',
      ),
    );

    _markers.removeWhere((m) => m.markerId.value == 'current_location');
    _markers.add(marker);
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

  // ── Marker building from MapDataCubit ─────────────────────────────────────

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

  double _poiHue(String layerKey) {
    switch (layerKey) {
      case 'Shelter':
        return BitmapDescriptor.hueGreen;
      case 'Hospital':
        return BitmapDescriptor.hueAzure;
      case 'LogisticsHub':
        return BitmapDescriptor.hueOrange;
      case 'RoadClosure':
        return BitmapDescriptor.hueRed;
      default:
        return BitmapDescriptor.hueYellow;
    }
  }

  double _incidentHue(String severity) {
    switch (severity.toLowerCase().trim()) {
      case 'critical':
        return BitmapDescriptor.hueRed;
      case 'high':
        return BitmapDescriptor.hueOrange;
      case 'medium':
        return BitmapDescriptor.hueYellow;
      case 'low':
        return BitmapDescriptor.hueGreen;
      default:
        return BitmapDescriptor.hueRose;
    }
  }

  bool _isActiveShelter(MapPoi poi) {
    return _layerKeyForCategory(poi.category) == 'Shelter' &&
        poi.status.toLowerCase().contains('active');
  }

  /// Rebuilds the POI + incident markers from cubit state, respecting the
  /// visible-layer toggles. Current-location marker is preserved.
  Set<Marker> _buildDataMarkers(MapDataState state) {
    final markers = <Marker>{};

    for (final poi in state.pois) {
      final layerKey = _layerKeyForCategory(poi.category);
      if (!state.visibleLayers.contains(layerKey)) continue;

      markers.add(
        Marker(
          markerId: MarkerId('poi_${poi.id}'),
          position: LatLng(poi.lat, poi.lng),
          icon: BitmapDescriptor.defaultMarkerWithHue(_poiHue(layerKey)),
          infoWindow: InfoWindow(title: poi.name, snippet: poi.category),
          onTap: () => _onPoiTapped(poi),
        ),
      );
    }

    if (state.visibleLayers.contains('incidents')) {
      for (final incident in state.activeIncidents) {
        final lat = incident.lat;
        final lng = incident.lng;
        if (lat == null || lng == null) continue;

        markers.add(
          Marker(
            markerId: MarkerId('incident_${incident.id}'),
            position: LatLng(lat, lng),
            icon: BitmapDescriptor.defaultMarkerWithHue(
              _incidentHue(incident.severity),
            ),
            infoWindow: InfoWindow(
              title: incident.title,
              snippet: '${incident.type} • ${incident.severity}',
            ),
            onTap: () => _onIncidentTapped(incident),
          ),
        );
      }
    }

    return markers;
  }

  /// Merges the current-location marker with the cubit-derived data markers.
  Set<Marker> _allMarkers(MapDataState state) {
    return {..._markers, ..._buildDataMarkers(state)};
  }

  // ── Affected areas / evacuation routes ────────────────────────────────────

  double _severityFillOpacity(String severity) {
    switch (severity.toLowerCase().trim()) {
      case 'critical':
        return 0.30;
      case 'high':
        return 0.24;
      case 'medium':
        return 0.18;
      default:
        return 0.14;
    }
  }

  Set<Polygon> _buildAffectedPolygons(MapDataState state) {
    if (!state.visibleLayers.contains('affectedAreas')) return const {};
    final polygons = <Polygon>{};
    for (final area in state.affectedAreas) {
      if (!area.isCircle && area.polygon.length >= 3) {
        final color = severityColor(context, area.severity);
        polygons.add(
          Polygon(
            polygonId: PolygonId('area_${area.id}'),
            points: area.polygon
                .map((p) => LatLng(p.lat, p.lng))
                .toList(growable: false),
            strokeColor: color,
            strokeWidth: 2,
            fillColor: color.withValues(
              alpha: _severityFillOpacity(area.severity),
            ),
            consumeTapEvents: true,
            onTap: () => _onAffectedAreaTapped(area),
          ),
        );
      }
    }
    return polygons;
  }

  Set<Circle> _buildAffectedCircles(MapDataState state) {
    if (!state.visibleLayers.contains('affectedAreas')) return const {};
    final circles = <Circle>{};
    for (final area in state.affectedAreas) {
      if (area.isCircle && area.radiusMeters != null) {
        final color = severityColor(context, area.severity);
        circles.add(
          Circle(
            circleId: CircleId('area_${area.id}'),
            center: LatLng(area.centerLat!, area.centerLng!),
            radius: area.radiusMeters!,
            strokeColor: color,
            strokeWidth: 2,
            fillColor: color.withValues(
              alpha: _severityFillOpacity(area.severity),
            ),
            consumeTapEvents: true,
            onTap: () => _onAffectedAreaTapped(area),
          ),
        );
      }
    }
    return circles;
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

  /// Merges the manual shelter route with the AI evacuation routes.
  Set<Polyline> _allPolylines(MapDataState state) {
    final lines = <Polyline>{..._polylines};
    if (state.visibleLayers.contains('evacRoutes')) {
      for (final route in state.evacuationRoutes) {
        if (route.points.length < 2) continue;
        lines.add(
          Polyline(
            polylineId: PolylineId('evac_${route.id}'),
            points: route.points
                .map((p) => LatLng(p.lat, p.lng))
                .toList(growable: false),
            color: _routeColor(route.safetyLevel),
            width: 5,
            patterns: [PatternItem.dash(30), PatternItem.gap(12)],
            consumeTapEvents: true,
            onTap: () => _onEvacRouteTapped(route),
          ),
        );
      }
    }
    return lines;
  }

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
      builder: (_) => EvacuationRouteSheet(route: route),
    );
  }

  // ── Marker tap handlers ───────────────────────────────────────────────────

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
      _drawRoute(LatLng(poi.lat, poi.lng));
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
                  padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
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
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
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
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                          itemCount: shelters.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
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
                                  color: cs.outlineVariant.withValues(alpha: 0.5),
                                ),
                              ),
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: const Color(0xFF10B981).withValues(alpha: 0.15),
                                  child: const Icon(
                                    Icons.night_shelter_rounded,
                                    color: Color(0xFF10B981),
                                  ),
                                ),
                                title: Text(
                                  s.name,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                                subtitle: Text(
                                  '${s.status} • $capacityStr'
                                  '${distKm != null ? ' • ${distKm.toStringAsFixed(1)} km' : ''}',
                                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                                ),
                                trailing: IconButton(
                                  icon: const Icon(Icons.directions_rounded, color: Color(0xFF2563EB)),
                                  tooltip: 'Route to Shelter',
                                  onPressed: () {
                                    Navigator.pop(ctx);
                                    _drawRoute(LatLng(s.lat, s.lng));
                                  },
                                ),
                                onTap: () {
                                  Navigator.pop(ctx);
                                  _mapController?.animateCamera(
                                    CameraUpdate.newLatLngZoom(
                                      LatLng(s.lat, s.lng),
                                      16,
                                    ),
                                  );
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

  // ── Map lifecycle ─────────────────────────────────────────────────────────

  void _onMapCreated(GoogleMapController controller) {
    if (!_controller.isCompleted) {
      _controller.complete(controller);
      _mapController = controller;
      if (_currentPosition != null) {
        Future.delayed(const Duration(milliseconds: 100), () {
          _mapController?.animateCamera(
            CameraUpdate.newLatLngZoom(
              LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
              15,
            ),
          );
        });
      }
    }
  }

  void _goToCurrentLocation() {
    if (_currentPosition != null && _mapController != null) {
      _mapController!.animateCamera(
        CameraUpdate.newLatLngZoom(
          LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
          15,
        ),
      );
    }
  }

  // ── Routing (preserved from original implementation) ───────────────────────

  /// Draws a route from the current location to [destination] via Routes API
  /// v2. If the request fails or exceeds [_routeTimeout], the partial overlay
  /// is removed and an error SnackBar is shown.
  Future<void> _drawRoute(LatLng destination) async {
    if (_currentPosition == null) return;

    final origin = LatLng(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
    );

    // Capture the route colour before any async gap.
    final routeColor = Theme.of(context).colorScheme.primary;

    try {
      final apiKey = dotenv.env['GOOGLE_MAPS_API_KEY'];

      if (apiKey == null || apiKey == 'YOUR_GOOGLE_MAPS_API_KEY_HERE') {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Google Maps API key not configured'),
              duration: Duration(seconds: 2),
            ),
          );
        }
        _drawSimpleRoute(origin, destination);
        return;
      }

      final url = Uri.parse(
        'https://routes.googleapis.com/directions/v2:computeRoutes',
      );

      final requestBody = {
        'origin': {
          'location': {
            'latLng': {
              'latitude': origin.latitude,
              'longitude': origin.longitude,
            },
          },
        },
        'destination': {
          'location': {
            'latLng': {
              'latitude': destination.latitude,
              'longitude': destination.longitude,
            },
          },
        },
        'travelMode': 'DRIVE',
        'routingPreference': 'TRAFFIC_AWARE',
        'computeAlternativeRoutes': false,
        'routeModifiers': {
          'avoidTolls': false,
          'avoidHighways': false,
          'avoidFerries': false,
        },
        'languageCode': 'en-US',
        'units': 'METRIC',
      };

      final response = await http
          .post(
            url,
            headers: {
              'Content-Type': 'application/json',
              'X-Goog-Api-Key': apiKey,
              'X-Goog-FieldMask': 'routes.duration,routes.distanceMeters,routes.polyline.encodedPolyline',
            },
            body: json.encode(requestBody),
          )
          .timeout(_routeTimeout);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        if (data['routes'] != null && (data['routes'] as List).isNotEmpty) {
          final route = data['routes'][0];

          if (route['polyline'] == null ||
              route['polyline']['encodedPolyline'] == null) {
            _drawSimpleRoute(origin, destination);
            return;
          }

          final encodedPolyline =
              route['polyline']['encodedPolyline'] as String;
          final decodedPoints = PolylinePoints.decodePolyline(encodedPolyline);

          final List<LatLng> polylineCoordinates = decodedPoints
              .map((point) => LatLng(point.latitude, point.longitude))
              .toList();

          if (polylineCoordinates.isEmpty) {
            _drawSimpleRoute(origin, destination);
            return;
          }

          final distanceMeters = route['distanceMeters'] as int;
          final durationString = route['duration'] as String;
          final durationSeconds = int.parse(durationString.replaceAll('s', ''));

          final distance = distanceMeters >= 1000
              ? '${(distanceMeters / 1000).toStringAsFixed(1)} km'
              : '$distanceMeters m';

          final duration = durationSeconds >= 3600
              ? '${(durationSeconds / 3600).toStringAsFixed(0)} hr ${((durationSeconds % 3600) / 60).toStringAsFixed(0)} min'
              : '${(durationSeconds / 60).toStringAsFixed(0)} min';

          final polyline = Polyline(
            polylineId: const PolylineId('route'),
            points: polylineCoordinates,
            color: routeColor,
            width: 5,
          );

          setState(() {
            _polylines.clear();
            _polylines.add(polyline);
          });

          _fitRouteBounds(origin, destination);

          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Route: $distance • $duration'),
                duration: const Duration(seconds: 3),
              ),
            );
          }
        } else {
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('No route found, showing direct path'),
                duration: Duration(seconds: 2),
              ),
            );
          }
          _drawSimpleRoute(origin, destination);
        }
      } else {
        final errorData = json.decode(response.body);
        final errorMessage =
            errorData['error']?['message'] ?? 'API request failed';

        // Remove any partial overlay on failure.
        setState(() => _polylines.clear());
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('Route API error: $errorMessage'),
              duration: const Duration(seconds: 3),
            ),
          );
        }
        _drawSimpleRoute(origin, destination);
      }
    } on TimeoutException {
      // Route request exceeded 10 s — remove partial overlay and report.
      setState(() => _polylines.clear());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Route request timed out. Please try again.'),
            duration: Duration(seconds: 3),
          ),
        );
      }
    } catch (e) {
      setState(() => _polylines.clear());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading route: ${e.toString()}'),
            duration: const Duration(seconds: 3),
          ),
        );
      }
      _drawSimpleRoute(origin, destination);
    }
  }

  void _drawSimpleRoute(LatLng origin, LatLng destination) {
    final List<LatLng> polylineCoordinates = [];
    polylineCoordinates.add(origin);

    final latDiff = destination.latitude - origin.latitude;
    final lngDiff = destination.longitude - origin.longitude;

    for (int i = 1; i <= 8; i++) {
      final progress = i / 9.0;
      polylineCoordinates.add(
        LatLng(
          origin.latitude + (latDiff * progress),
          origin.longitude + (lngDiff * progress),
        ),
      );
    }

    polylineCoordinates.add(destination);

    final theme = Theme.of(context).colorScheme;
    final polyline = Polyline(
      polylineId: const PolylineId('route'),
      points: polylineCoordinates,
      color: theme.primary,
      width: 5,
      patterns: [PatternItem.dash(20), PatternItem.gap(10)],
    );

    setState(() {
      _polylines.clear();
      _polylines.add(polyline);
    });

    _fitRouteBounds(origin, destination);
  }

  void _fitRouteBounds(LatLng origin, LatLng destination) {
    final bounds = LatLngBounds(
      southwest: LatLng(
        origin.latitude < destination.latitude
            ? origin.latitude
            : destination.latitude,
        origin.longitude < destination.longitude
            ? origin.longitude
            : destination.longitude,
      ),
      northeast: LatLng(
        origin.latitude > destination.latitude
            ? origin.latitude
            : destination.latitude,
        origin.longitude > destination.longitude
            ? origin.longitude
            : destination.longitude,
      ),
    );

    _mapController?.animateCamera(CameraUpdate.newLatLngBounds(bounds, 100));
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
        title: Text('Map', style: TextStyle(fontWeight: FontWeight.w800, color: palette.ink),),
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
          IconButton(
            icon: const Icon(Icons.my_location),
            onPressed: _goToCurrentLocation,
            tooltip: 'Go to my location',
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
              GoogleMap(
                onMapCreated: _onMapCreated,
                initialCameraPosition: CameraPosition(
                  target: initialPosition,
                  zoom: 15,
                ),
                markers: _allMarkers(state),
                polylines: _allPolylines(state),
                polygons: _buildAffectedPolygons(state),
                circles: _buildAffectedCircles(state),
                myLocationEnabled: true,
                myLocationButtonEnabled: false,
                zoomControlsEnabled: false,
                mapType: MapType.normal,
              ),

              // Location info card at top
              Positioned(
                top: 16,
                left: 16,
                right: 16,
                child: Card(
                  color: cs.surface,
                  child: Padding(
                    padding: const EdgeInsets.all(12.0),
                    child: Row(
                      children: [
                        Icon(Icons.location_on, size: 20, color: cs.primary),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _currentAddress ?? 'Getting address...',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: BlocBuilder<MapDataCubit, MapDataState>(
        builder: (context, state) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              FloatingActionButton.extended(
                heroTag: 'map_shelters_fab',
                onPressed: () => _openShelterDirectory(state),
                backgroundColor: const Color(0xFF0D9488),
                foregroundColor: Colors.white,
                icon: const Icon(Icons.night_shelter_rounded, size: 20),
                label: const Text('Shelters', style: TextStyle(fontWeight: FontWeight.w700)),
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
              FloatingActionButton(
                heroTag: 'map_location_fab',
                onPressed: _goToCurrentLocation,
                tooltip: 'Go to my location',
                child: const Icon(Icons.my_location),
              ),
            ],
          );
        },
      ),
    );
  }
}
