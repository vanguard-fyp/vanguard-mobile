import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:vanguard_mobile/core/theme/home_palette.dart';
import 'package:vanguard_mobile/data/model/map/map_focus.dart';

/// Hands driving directions to Google Maps — the secondary option, for
/// turn-by-turn voice guidance and live traffic the in-app map lacks.
Future<bool> openExternalDirections(double lat, double lng) => launchUrl(
  Uri.https('www.google.com', '/maps/dir/', {
    'api': '1',
    'destination': '$lat,$lng',
    'travelmode': 'driving',
  }),
  mode: LaunchMode.externalApplication,
);

/// "View on map" (our own Map tab, focused on the point) with a secondary
/// "Navigate with Google Maps" hand-off underneath.
class LocationMapActions extends StatelessWidget {
  const LocationMapActions({
    super.key,
    required this.lat,
    required this.lng,
    required this.name,
    this.place,
  });

  final double lat;
  final double lng;

  /// Title for the map pin.
  final String name;

  /// Location text for the map's search box (e.g. "Kota Bharu, Kelantan").
  final String? place;

  @override
  Widget build(BuildContext context) {
    final palette = HomePalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        OutlinedButton.icon(
          onPressed: () {
            HapticFeedback.selectionClick();
            context.go(
              MapFocus(point: LatLng(lat, lng), name: name, place: place).toLocation(),
            );
          },
          icon: const Icon(Icons.map_rounded, size: 18),
          label: const Text(
            'View on map',
            style: TextStyle(fontWeight: FontWeight.w700),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: palette.discIcon,
            side: BorderSide(color: palette.discIcon),
            minimumSize: const Size(double.infinity, 46),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
          ),
        ),
        const SizedBox(height: 4),
        TextButton.icon(
          onPressed: () {
            HapticFeedback.selectionClick();
            openExternalDirections(lat, lng);
          },
          icon: const Icon(Icons.open_in_new_rounded, size: 16),
          label: const Text(
            'Navigate with Google Maps',
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          style: TextButton.styleFrom(foregroundColor: palette.inkSoft),
        ),
      ],
    );
  }
}
