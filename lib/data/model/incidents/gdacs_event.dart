import 'package:flutter/material.dart';
import 'package:vanguard_mobile/core/theme/app_colors.dart';

class GdacsEvent {
  final String title;
  final String description;
  final DateTime date;
  final double lat;
  final double lon;

  // Additional fields from GDACS XML
  final String? eventId;
  final String? eventType;
  final String? alertLevel;
  final String? link;
  final String? imageUrl;
  final DateTime? dateAdded;
  final DateTime? dateModified;
  final DateTime? fromDate;
  final DateTime? toDate;
  final int? durationInWeek;
  final String? affectedCountries;
  final bool? isCurrent;
  final bool? isTemporary;
  final String? severity;

  GdacsEvent({
    required this.title,
    required this.description,
    required this.date,
    required this.lat,
    required this.lon,
    this.eventId,
    this.eventType,
    this.alertLevel,
    this.link,
    this.imageUrl,
    this.dateAdded,
    this.dateModified,
    this.fromDate,
    this.toDate,
    this.durationInWeek,
    this.affectedCountries,
    this.isCurrent,
    this.isTemporary,
    this.severity,
  });

  /// Builds an event from the Vanguard API `/incidents/global` JSON shape
  /// (keys: eventId, title, description, hazardCode, alertLevel, lat, lng,
  /// date, severity, country, link).
  factory GdacsEvent.fromApiJson(Map<String, dynamic> json) {
    double toD(dynamic v) =>
        v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);
    return GdacsEvent(
      title: (json['title'] ?? 'Global Disaster Alert').toString(),
      description: (json['description'] ?? '').toString(),
      date: DateTime.tryParse('${json['date'] ?? ''}') ?? DateTime.now(),
      lat: toD(json['lat']),
      lon: toD(json['lng'] ?? json['lon']),
      eventId: (json['eventId'] ?? json['id'])?.toString(),
      eventType: (json['hazardCode'] ?? json['eventType'])?.toString(),
      alertLevel: json['alertLevel']?.toString(),
      link: json['link']?.toString(),
      affectedCountries: json['country']?.toString(),
      isCurrent: json['isCurrent'] as bool? ?? true,
      severity: json['severity']?.toString(),
    );
  }

  // Helper to get color based on alert level
  Color get alertColor {
    switch (alertLevel?.toLowerCase()) {
      case 'red':
        return AppColors.criticalBrick;
      case 'orange':
        return Colors.orange;
      case 'green':
        return Colors.green;
      default:
        return Colors.grey;
    }
  }

  /// Readable hazard name from the GDACS code (EQ, TC, FL, ...), falling
  /// back to the title. Used for labels and the hazard artwork.
  String get hazardName {
    switch ((eventType ?? '').toUpperCase()) {
      case 'EQ':
        return 'Earthquake';
      case 'TC':
        return 'Tropical Cyclone';
      case 'FL':
        return 'Flood';
      case 'VO':
        return 'Volcano';
      case 'DR':
        return 'Drought';
      case 'WF':
        return 'Wildfire';
      case 'TS':
        return 'Tsunami';
    }
    final t = title.toLowerCase();
    for (final name in const [
      'Earthquake',
      'Cyclone',
      'Flood',
      'Volcano',
      'Drought',
      'Wildfire',
      'Tsunami',
    ]) {
      if (t.contains(name.toLowerCase())) return name;
    }
    return (eventType ?? '').isEmpty ? 'Global alert' : eventType!;
  }

  // Helper to get icon based on event type
  IconData get eventIcon {
    final titleLower = title.toLowerCase();
    if (titleLower.contains('earthquake') || eventType == 'EQ') {
      return Icons.landscape;
    } else if (titleLower.contains('cyclone') || eventType == 'TC') {
      return Icons.air;
    } else if (titleLower.contains('flood') || eventType == 'FL') {
      return Icons.water;
    } else if (titleLower.contains('volcano') || eventType == 'VO') {
      return Icons.whatshot;
    } else if (titleLower.contains('drought') || eventType == 'DR') {
      return Icons.terrain;
    } else if (eventType == 'TS') {
      return Icons.waves;
    }
    return Icons.warning_amber_rounded;
  }

  // Helper to get badge color
  Color get badgeColor {
    final titleLower = title.toLowerCase();
    if (titleLower.contains('earthquake') || eventType == 'EQ') {
      return Colors.orange;
    } else if (titleLower.contains('cyclone') || eventType == 'TC') {
      return Colors.blue;
    } else if (titleLower.contains('flood') || eventType == 'FL') {
      return Colors.lightBlue;
    } else if (titleLower.contains('volcano') || eventType == 'VO') {
      return Colors.deepOrange;
    } else if (titleLower.contains('drought') || eventType == 'DR') {
      return Colors.brown;
    }
    return AppColors.criticalBrick;
  }
}
