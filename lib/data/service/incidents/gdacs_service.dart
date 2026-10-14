import 'dart:convert';

import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:xml/xml.dart';
import 'package:vanguard_mobile/core/config/app_config.dart';
import 'package:vanguard_mobile/data/model/incidents/gdacs_event.dart';

// Default UAE bounding box used when no position is available
const double _uaeLatMin = 22.5;
const double _uaeLatMax = 26.5;
const double _uaeLonMin = 51.0;
const double _uaeLonMax = 56.5;

/// GDACS hazard type codes supported by the RSS feed.
const List<String> gdacsHazards = ['EQ', 'TC', 'VO', 'FL', 'TS', 'DR'];

/// Pure data service for fetching and parsing GDACS disaster alerts.
///
/// No BLoC, Cubit, or Riverpod dependencies — this class only deals with
/// HTTP requests and XML parsing.
class GdacsService {
  const GdacsService();

  // ---------------------------------------------------------------------------
  // Public API
  // ---------------------------------------------------------------------------

  /// Fetches GDACS alerts that fall within a bounding box around [position].
  ///
  /// When [position] is `null` the UAE bounding box is used as the fallback
  /// region (±2.5° around the device position otherwise).
  ///
  /// Returns an empty list on any network or parse failure.
  Future<List<GdacsEvent>> fetchLocalAlerts(Position? position) async {
    double latMin, latMax, lonMin, lonMax;

    if (position != null) {
      latMin = position.latitude - 2.5;
      latMax = position.latitude + 2.5;
      lonMin = position.longitude - 2.5;
      lonMax = position.longitude + 2.5;
    } else {
      latMin = _uaeLatMin;
      latMax = _uaeLatMax;
      lonMin = _uaeLonMin;
      lonMax = _uaeLonMax;
    }

    bool inBox(GdacsEvent e) =>
        e.lat >= latMin &&
        e.lat <= latMax &&
        e.lon >= lonMin &&
        e.lon <= lonMax;

    // Prefer the backend feed (reliable + cached), filtered to the box.
    final viaBackend = await _fetchGlobalFromBackend();
    if (viaBackend.isNotEmpty) {
      final filtered = viaBackend.where(inBox).toList()
        ..sort((a, b) => b.date.compareTo(a.date));
      return filtered;
    }

    // Offline fallback: direct RSS per hazard, fetched in parallel.
    final events = (await _fetchAllHazards()).where(inBox).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    return events;
  }

  /// Fetches all GDACS alerts globally, without any geographic filter.
  ///
  /// Prefers the Vanguard API's `/incidents/global` endpoint (reliable, 5-min
  /// server-side cache — avoids client-side RSS scraping and rate limits), and
  /// falls back to direct GDACS RSS parsing when the backend is unreachable.
  Future<List<GdacsEvent>> fetchGlobalAlerts() async {
    final viaBackend = await _fetchGlobalFromBackend();
    if (viaBackend.isNotEmpty) return viaBackend;

    // Offline fallback: direct RSS, all hazard feeds in parallel.
    final events = await _fetchAllHazards()
      ..sort((a, b) => b.date.compareTo(a.date));
    return events;
  }

  // ---------------------------------------------------------------------------
  // Private helpers
  // ---------------------------------------------------------------------------

  // Same resolution as the other API clients (handles the emulator / USB
  // phone / LAN host swap); reading .env directly pointed phones at 10.0.2.2.
  String get _apiBase => AppConfig.apiBaseUrl;

  /// Fetches the global disaster feed from the Vanguard API. Returns an empty
  /// list on any failure so callers can fall back to direct RSS.
  Future<List<GdacsEvent>> _fetchGlobalFromBackend() async {
    final base = _apiBase;
    if (base.isEmpty) return const [];
    try {
      final response = await http
          .get(
            Uri.parse('$base/incidents/global'),
            headers: const {'Accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 6));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return const [];
      }
      final decoded = jsonDecode(response.body);
      final list = decoded is List
          ? decoded
          : (decoded is Map
                ? (decoded['data'] ?? decoded['events'] ?? [])
                : []);
      final events = (list as List)
          .whereType<Map>()
          .map((e) => GdacsEvent.fromApiJson(Map<String, dynamic>.from(e)))
          .toList();
      events.sort((a, b) => b.date.compareTo(a.date));
      return events;
    } catch (_) {
      return const [];
    }
  }

  Future<List<GdacsEvent>> _fetchAllHazards() async {
    final perHazard = await Future.wait(gdacsHazards.map(_fetchHazard));
    return [for (final list in perHazard) ...list];
  }

  /// Downloads the RSS feed for a single [hazard] type and parses all items.
  /// Returns an empty list on HTTP error or XML parse failure.
  Future<List<GdacsEvent>> _fetchHazard(String hazard) async {
    try {
      final url = 'https://www.gdacs.org/xml/rss.xml?type=$hazard';
      final response = await http
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 10));
      if (response.statusCode != 200) return [];

      final document = XmlDocument.parse(response.body);
      final items = document.findAllElements('item');

      final events = <GdacsEvent>[];
      for (final item in items) {
        try {
          events.add(_parseGdacsEvent(item, hazard));
        } catch (_) {
          // Skip malformed items and continue parsing the rest.
          continue;
        }
      }
      return events;
    } catch (_) {
      return [];
    }
  }

  /// Parses a single RSS `<item>` element into a [GdacsEvent].
  GdacsEvent _parseGdacsEvent(XmlElement item, String eventType) {
    final title = item.getElement('title')?.innerText ?? 'Unknown event';
    final description = item.getElement('description')?.innerText ?? '';
    final pubDate = item.getElement('pubDate')?.innerText ?? '';
    final date = DateTime.tryParse(pubDate) ?? DateTime.now();

    final link = item.getElement('link')?.innerText;
    final imageUrl = item.getElement('enclosure')?.getAttribute('url');
    final guid = item.getElement('guid')?.innerText;

    final dateAddedStr = item
        .findElements('gdacs:dateadded')
        .firstOrNull
        ?.innerText;
    final dateAdded = dateAddedStr != null
        ? DateTime.tryParse(dateAddedStr)
        : null;

    final dateModifiedStr = item
        .findElements('gdacs:datemodified')
        .firstOrNull
        ?.innerText;
    final dateModified = dateModifiedStr != null
        ? DateTime.tryParse(dateModifiedStr)
        : null;

    final fromDateStr = item
        .findElements('gdacs:fromdate')
        .firstOrNull
        ?.innerText;
    final fromDate = fromDateStr != null
        ? DateTime.tryParse(fromDateStr)
        : null;

    final toDateStr = item.findElements('gdacs:todate').firstOrNull?.innerText;
    final toDate = toDateStr != null ? DateTime.tryParse(toDateStr) : null;

    final durationStr = item
        .findElements('gdacs:durationinweek')
        .firstOrNull
        ?.innerText;
    final durationInWeek = durationStr != null
        ? int.tryParse(durationStr)
        : null;

    final isCurrentStr = item
        .findElements('gdacs:iscurrent')
        .firstOrNull
        ?.innerText;
    final isCurrent = isCurrentStr?.toLowerCase() == 'true';

    final isTemporaryStr = item
        .findElements('gdacs:temporary')
        .firstOrNull
        ?.innerText;
    final isTemporary = isTemporaryStr?.toLowerCase() == 'true';

    final severity = item.findElements('dc:subject').firstOrNull?.innerText;

    // Extract alert level from the human-readable description text.
    String? alertLevel;
    final alertMatch = RegExp(r'notification level is (\w+)')
        .firstMatch(description);
    if (alertMatch != null) {
      alertLevel = alertMatch.group(1);
    }

    // Extract affected countries from the title (e.g. "Earthquake in Turkey").
    String? affectedCountries;
    if (title.contains(' in ')) {
      affectedCountries = title.split(' in ').last;
    }

    double lat = 0;
    double lon = 0;

    // Prefer the structured geo:Point element.
    final geoPoint = item.findElements('geo:Point').firstOrNull;
    if (geoPoint != null) {
      final latStr = geoPoint.findElements('geo:lat').firstOrNull?.innerText;
      final lonStr = geoPoint.findElements('geo:long').firstOrNull?.innerText;
      if (latStr != null && lonStr != null) {
        lat = double.tryParse(latStr.trim()) ?? 0;
        lon = double.tryParse(lonStr.trim()) ?? 0;
      }
    }

    // Fallback: regex extraction from description text (used for EQ/TC).
    if (lat == 0 && lon == 0) {
      final regex = RegExp(
        r'Latitude: ([\d.-]+).*Longitude: ([\d.-]+)',
        dotAll: true,
      );
      final match = regex.firstMatch(description);
      if (match != null) {
        lat = double.tryParse(match.group(1)!) ?? 0;
        lon = double.tryParse(match.group(2)!) ?? 0;
      }
    }

    return GdacsEvent(
      title: title,
      description: description,
      date: date,
      lat: lat,
      lon: lon,
      eventId: guid,
      eventType: eventType,
      alertLevel: alertLevel,
      link: link,
      imageUrl: imageUrl,
      dateAdded: dateAdded,
      dateModified: dateModified,
      fromDate: fromDate,
      toDate: toDate,
      durationInWeek: durationInWeek,
      affectedCountries: affectedCountries,
      isCurrent: isCurrent,
      isTemporary: isTemporary,
      severity: severity,
    );
  }
}
