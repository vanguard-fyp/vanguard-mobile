import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';
import 'package:flutter_polyline_points/flutter_polyline_points.dart';
import 'package:supabase_flutter/supabase_flutter.dart' hide MapType;
import 'package:http/http.dart' as http;
import 'package:flutter_dotenv/flutter_dotenv.dart';

class MapPage extends StatefulWidget {
  const MapPage({super.key});

  @override
  State<MapPage> createState() => _MapPageState();
}

class _MapPageState extends State<MapPage> with AutomaticKeepAliveClientMixin {
  final Completer<GoogleMapController> _controller = Completer();
  GoogleMapController? _mapController;
  Position? _currentPosition;
  String? _currentAddress;
  bool _isLoading = true;
  String? _errorMessage;

  final Set<Marker> _markers = {};
  final Set<Polyline> _polylines = {};
  StreamSubscription<Position>? _positionStreamSubscription;

  final bool _showResourceCenters = true;
  String? _selectedResourceType;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _initializeLocation();
  }

  @override
  void dispose() {
    _positionStreamSubscription?.cancel();
    _mapController?.dispose();
    super.dispose();
  }

  Future<void> _initializeLocation() async {
    try {
      // Check if location services are enabled
      bool serviceEnabled = await Geolocator.isLocationServiceEnabled();

      if (!serviceEnabled) {
        setState(() {
          _errorMessage = 'Location services are disabled. Please enable them.';
          _isLoading = false;
        });
        return;
      }

      // Check location permissions
      LocationPermission permission = await Geolocator.checkPermission();

      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();

        if (permission == LocationPermission.denied) {
          setState(() {
            _errorMessage =
                'Location permission denied. Please grant permission in settings.';
            _isLoading = false;
          });
          return;
        }
      }

      if (permission == LocationPermission.deniedForever) {
        setState(() {
          _errorMessage =
              'Location permissions are permanently denied. Please enable in settings.';
          _isLoading = false;
        });
        return;
      }

      // Get current position with timeout
      Position position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 10),
        ),
      );

      if (mounted) {
        setState(() {
          _currentPosition = position;
          _isLoading = false;
          _addCurrentLocationMarker();
        });

        // Get address for current location
        _getAddressFromCoordinates();

        // Move map to current location immediately
        _mapController?.animateCamera(
          CameraUpdate.newLatLngZoom(
            LatLng(position.latitude, position.longitude),
            15,
          ),
        );

        // Load nearby resource centers
        _loadResourceCenters();

        // Start real-time location updates
        _startLocationUpdates();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage =
              'Error getting location: $e\n\nPlease check permissions in Settings.';
          _isLoading = false;
        });
      }
    }
  }

  void _startLocationUpdates() {
    const LocationSettings locationSettings = LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 10, // Update every 10 meters
    );

    _positionStreamSubscription =
        Geolocator.getPositionStream(locationSettings: locationSettings).listen(
          (Position position) {
            setState(() {
              _currentPosition = position;
              _addCurrentLocationMarker();
            });

            // Get updated address
            _getAddressFromCoordinates();

            // Animate camera to new position
            _mapController?.animateCamera(
              CameraUpdate.newLatLng(
                LatLng(position.latitude, position.longitude),
              ),
            );
          },
        );
  }

  void _addCurrentLocationMarker() {
    if (_currentPosition == null) return;

    final marker = Marker(
      markerId: const MarkerId('current_location'),
      position: LatLng(_currentPosition!.latitude, _currentPosition!.longitude),
      icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue),
      infoWindow: const InfoWindow(
        title: 'Your Location',
        snippet: 'You are here',
      ),
    );

    setState(() {
      _markers.removeWhere((m) => m.markerId.value == 'current_location');
      _markers.add(marker);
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
      // Silently fail - address is optional
    }
  }

  // Get icon for resource type
  IconData _getResourceIcon(String type) {
    switch (type) {
      case 'hospital':
        return Icons.local_hospital;
      case 'shelter':
        return Icons.home;
      case 'fire_station':
        return Icons.local_fire_department;
      case 'police_station':
        return Icons.local_police;
      case 'food_bank':
        return Icons.restaurant;
      case 'community_center':
        return Icons.people;
      default:
        return Icons.place;
    }
  }

  // Get color for resource type
  Color _getResourceColor(String type) {
    switch (type) {
      case 'hospital':
        return Colors.red;
      case 'shelter':
        return Colors.orange;
      case 'fire_station':
        return Colors.deepOrange;
      case 'police_station':
        return Colors.blue;
      case 'food_bank':
        return Colors.green;
      case 'community_center':
        return Colors.purple;
      default:
        return Colors.grey;
    }
  }

  // Create custom marker from icon
  Future<BitmapDescriptor> _createCustomMarker(
    IconData iconData,
    Color color,
  ) async {
    // For now, use default markers with hue
    // You can implement custom icon rendering here if needed
    final hue = _colorToHue(color);
    return BitmapDescriptor.defaultMarkerWithHue(hue);
  }

  // Convert color to hue
  double _colorToHue(Color color) {
    if (color == Colors.red) return BitmapDescriptor.hueRed;
    if (color == Colors.orange) return BitmapDescriptor.hueOrange;
    if (color == Colors.blue) return BitmapDescriptor.hueBlue;
    if (color == Colors.green) return BitmapDescriptor.hueGreen;
    if (color == Colors.purple) return BitmapDescriptor.hueViolet;
    if (color == Colors.deepOrange) return BitmapDescriptor.hueRose;
    return BitmapDescriptor.hueYellow;
  }

  // Load nearby resource centers
  Future<void> _loadResourceCenters() async {
    if (_currentPosition == null) return;

    try {
      final supabase = Supabase.instance.client;

      final response = await supabase.rpc(
        'get_nearby_resource_centers',
        params: {
          'user_lat': _currentPosition!.latitude,
          'user_lng': _currentPosition!.longitude,
          'radius_km': 10.0,
          if (_selectedResourceType != null)
            'center_type': _selectedResourceType,
        },
      );

      if (mounted && _showResourceCenters && response != null) {
        final List<Marker> newMarkers = [];

        for (var center in response) {
          final type = center['type'] as String;
          final color = _getResourceColor(type);
          final icon = await _createCustomMarker(_getResourceIcon(type), color);

          final marker = Marker(
            markerId: MarkerId('resource_${center['id']}'),
            position: LatLng(
              center['latitude'] as double,
              center['longitude'] as double,
            ),
            icon: icon,
            infoWindow: InfoWindow(
              title: center['name'] as String,
              snippet:
                  '${_getTypeLabel(type)} • ${(center['distance_km'] as double).toStringAsFixed(1)} km away',
            ),
            onTap: () => _showResourceDetails(center),
          );

          newMarkers.add(marker);
        }

        // Add all markers at once
        if (mounted) {
          setState(() {
            // Keep current location marker and add resource markers
            _markers.removeWhere(
              (m) => m.markerId.value.startsWith('resource_'),
            );
            _markers.addAll(newMarkers);
          });
        }
      }
    } catch (e) {
      // Log error for debugging
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error loading resource centers: ${e.toString()}'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  // Show resource center details
  void _showResourceDetails(Map<String, dynamic> center) {
    final theme = Theme.of(context).colorScheme;

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: EdgeInsets.only(
          bottom:
              MediaQuery.of(context).viewInsets.bottom +
              20, // Add extra padding for bottom nav
        ),
        child: Container(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header with icon
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _getResourceColor(
                        center['type'] as String,
                      ).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Icon(
                      _getResourceIcon(center['type'] as String),
                      color: _getResourceColor(center['type'] as String),
                      size: 32,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          center['name'] as String,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _getTypeLabel(center['type'] as String),
                          style: TextStyle(
                            fontSize: 14,
                            color: Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),

              // Details
              if (center['address'] != null) ...[
                _buildDetailRow(Icons.location_on, center['address'] as String),
                const SizedBox(height: 12),
              ],
              if (center['phone'] != null) ...[
                _buildDetailRow(Icons.phone, center['phone'] as String),
                const SizedBox(height: 12),
              ],
              _buildDetailRow(
                Icons.directions,
                '${(center['distance_km'] as double).toStringAsFixed(1)} km away',
              ),
              if (center['capacity'] != null) ...[
                const SizedBox(height: 12),
                _buildDetailRow(
                  Icons.people,
                  'Capacity: ${center['capacity']}',
                ),
              ],
              const SizedBox(height: 20),

              // Action buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _drawRoute(
                          LatLng(
                            center['latitude'] as double,
                            center['longitude'] as double,
                          ),
                        );
                      },
                      icon: const Icon(Icons.route),
                      label: const Text('Show Route'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _navigateToLocation(
                          center['latitude'] as double,
                          center['longitude'] as double,
                          center['name'] as String,
                        );
                      },
                      icon: const Icon(Icons.navigation),
                      label: const Text('Navigate'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: theme.primary,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                      ),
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

  // Build detail row
  Widget _buildDetailRow(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, size: 20, color: Colors.grey[600]),
        const SizedBox(width: 12),
        Expanded(child: Text(text, style: const TextStyle(fontSize: 15))),
      ],
    );
  }

  // Navigate to location using external map app
  void _navigateToLocation(double lat, double lng, String name) async {
    // This will open the location in the device's default map app
    // For iOS: Apple Maps
    // For Android: Google Maps


    // You can also use url_launcher package for better control:
    // final uri = Uri.parse(url);
    // if (await canLaunchUrl(uri)) {
    //   await launchUrl(uri, mode: LaunchMode.externalApplication);
    // }

    // For now, just show the route on the map
    _drawRoute(LatLng(lat, lng));

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Showing route to $name'),
        action: SnackBarAction(
          label: 'Open Maps',
          onPressed: () {
            // Open external maps app
          },
        ),
      ),
    );
  }

  // Get type label
  String _getTypeLabel(String type) {
    switch (type) {
      case 'hospital':
        return 'Hospital';
      case 'shelter':
        return 'Shelter';
      case 'fire_station':
        return 'Fire Station';
      case 'police_station':
        return 'Police Station';
      case 'food_bank':
        return 'Food Bank';
      case 'community_center':
        return 'Community Center';
      default:
        return type;
    }
  }

  void _onMapCreated(GoogleMapController controller) {
    if (!_controller.isCompleted) {
      _controller.complete(controller);
      _mapController = controller;
      // Immediately move to current location if available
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

  // Draw route between current location and destination using Routes API v2
  Future<void> _drawRoute(LatLng destination) async {
    if (_currentPosition == null) return;

    final origin = LatLng(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
    );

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

      // Use Routes API v2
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

      final response = await http.post(
        url,
        headers: {
          'Content-Type': 'application/json',
          'X-Goog-Api-Key': apiKey,
          'X-Goog-FieldMask':
              'routes.duration,routes.distanceMeters,routes.polyline.encodedPolyline',
        },
        body: json.encode(requestBody),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);

        if (data['routes'] != null && (data['routes'] as List).isNotEmpty) {
          final route = data['routes'][0];

          // Check if polyline exists
          if (route['polyline'] == null ||
              route['polyline']['encodedPolyline'] == null) {
            _drawSimpleRoute(origin, destination);
            return;
          }

          // Get the encoded polyline from Routes API v2
          final encodedPolyline =
              route['polyline']['encodedPolyline'] as String;
          final decodedPoints = PolylinePoints.decodePolyline(encodedPolyline);

          // Convert to LatLng
          final List<LatLng> polylineCoordinates = decodedPoints
              .map((point) => LatLng(point.latitude, point.longitude))
              .toList();

          if (polylineCoordinates.isEmpty) {
            _drawSimpleRoute(origin, destination);
            return;
          }

          // Get distance and duration
          final distanceMeters = route['distanceMeters'] as int;
          final durationString = route['duration'] as String;
          final durationSeconds = int.parse(durationString.replaceAll('s', ''));

          // Format distance
          final distance = distanceMeters >= 1000
              ? '${(distanceMeters / 1000).toStringAsFixed(1)} km'
              : '$distanceMeters m';

          // Format duration
          final duration = durationSeconds >= 3600
              ? '${(durationSeconds / 3600).toStringAsFixed(0)} hr ${((durationSeconds % 3600) / 60).toStringAsFixed(0)} min'
              : '${(durationSeconds / 60).toStringAsFixed(0)} min';

          final polyline = Polyline(
            polylineId: const PolylineId('route'),
            points: polylineCoordinates,
            color: Colors.blue,
            width: 5,
          );

          setState(() {
            _polylines.clear();
            _polylines.add(polyline);
          });

          // Adjust camera to show entire route
          _fitRouteBounds(origin, destination);

          // Show route info
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Route: $distance • $duration'),
                duration: const Duration(seconds: 3),
              ),
            );
          }
        } else {
          // No routes found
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
        // API error
        final errorData = json.decode(response.body);
        final errorMessage =
            errorData['error']?['message'] ?? 'API request failed';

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
    } catch (e) {
      // Exception occurred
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

  // Fallback to simple route if API fails
  void _drawSimpleRoute(LatLng origin, LatLng destination) {
    final List<LatLng> polylineCoordinates = [];

    polylineCoordinates.add(origin);

    // Add intermediate points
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

    final polyline = Polyline(
      polylineId: const PolylineId('route'),
      points: polylineCoordinates,
      color: Colors.blue,
      width: 5,
      patterns: [PatternItem.dash(20), PatternItem.gap(10)],
    );

    setState(() {
      _polylines.clear();
      _polylines.add(polyline);
    });

    _fitRouteBounds(origin, destination);
  }

  // Fit camera bounds to show entire route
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

    _mapController?.animateCamera(
      CameraUpdate.newLatLngBounds(bounds, 100), // 100 pixels padding
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context); // Required for AutomaticKeepAliveClientMixin
    final theme = Theme.of(context).colorScheme;

    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Map')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: theme.primary),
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
              Icon(Icons.error_outline, size: 64, color: theme.error),
              const SizedBox(height: 16),
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: TextStyle(color: theme.error),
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

    // Only show map after we have the actual location
    if (_currentPosition == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Map')),
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CircularProgressIndicator(color: theme.primary),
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

    return Scaffold(
      appBar: AppBar(
        title: const Text('Map'),
        actions: [
          IconButton(
            icon: const Icon(Icons.my_location),
            onPressed: _goToCurrentLocation,
            tooltip: 'Go to my location',
          ),
        ],
      ),
      body: Stack(
        children: [
          GoogleMap(
            onMapCreated: _onMapCreated,
            initialCameraPosition: CameraPosition(
              target: initialPosition,
              zoom: 15,
            ),
            markers: _markers,
            polylines: _polylines,
            myLocationEnabled: true,
            myLocationButtonEnabled: false,
            zoomControlsEnabled: false,
            mapType: MapType.normal,
            // Removed onTap to prevent adding markers when tapping map
          ),

          // Location info card at top
          if (_currentPosition != null)
            Positioned(
              top: 16,
              left: 16,
              right: 16,
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(12.0),
                  child: Row(
                    children: [
                      const Icon(Icons.location_on, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _currentAddress ?? 'Getting address...',
                          style: const TextStyle(fontSize: 14),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: _goToCurrentLocation,
        child: const Icon(Icons.my_location),
      ),
    );
  }
}
