class LocalIncident {
  const LocalIncident({
    required this.id,
    required this.displayId,
    required this.title,
    required this.type,
    required this.location,
    this.state,
    this.district,
    this.postcode,
    this.lat,
    this.lng,
    required this.severity,
    required this.status,
    this.affectedPopulation,
    this.populationState = 'unknown',
    this.description,
    this.aiPriorityScore,
    required this.timestamp,
    this.reporterContact,
    this.mediaUrls = const [],
    this.verified = false,
    this.verifiedAt,
    this.resolvedAt,
    this.verifiedBy,
  });

  final String id;
  final String displayId;
  final String title;
  final String type; // Flood | Flash Flood | Landslide | …
  final String location;
  final String? state;
  final String? district;
  final String? postcode;
  final double? lat;
  final double? lng;
  final String severity; // Critical | High | Medium | Low
  final String status; // Active | Pending | Responding | Resolved | Rejected
  final int? affectedPopulation;
  final String populationState;
  final String? description;
  final int? aiPriorityScore; // 0–100
  final DateTime timestamp;
  final String? reporterContact;
  final List<String> mediaUrls;
  final bool verified;
  final DateTime? verifiedAt;
  final DateTime? resolvedAt;
  final String? verifiedBy;

  factory LocalIncident.fromJson(Map<String, dynamic> json) {
    final statusStr = (json['status'] ?? '').toString();
    final verifiedVal =
        json['verified'] == true ||
        statusStr.toLowerCase() == 'verified' ||
        statusStr.toLowerCase() == 'active' ||
        statusStr.toLowerCase() == 'responding' ||
        statusStr.toLowerCase() == 'resolved' ||
        json['verified_at'] != null;
    // The API sends position as `coordinates: [lat, lng]`; older payloads
    // used flat lat/lng fields.
    final coords = json['coordinates'];
    final pair = coords is List && coords.length >= 2 ? coords : null;

    return LocalIncident(
      id: (json['id'] ?? '').toString(),
      displayId: (json['display_id'] ?? json['displayId'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      type: (json['type'] ?? '').toString(),
      location: (json['location'] ?? '').toString(),
      state: json['state'] as String?,
      district: json['district'] as String?,
      postcode: json['postcode'] as String?,
      lat: _toDouble(json['lat'] ?? json['latitude'] ?? pair?[0]),
      lng: _toDouble(json['lng'] ?? json['longitude'] ?? pair?[1]),
      severity: (json['severity'] ?? '').toString(),
      status: statusStr,
      affectedPopulation:
          (json['field_verification'] is Map &&
              json['field_verification']['affected_population'] == 'unknown')
          ? null
          : _toInt(json['affected_population']),
      populationState:
          (json['field_verification'] is Map
                  ? json['field_verification']['affected_population']
                  : null)
              ?.toString() ??
          (json['affected_population'] == null ? 'unknown' : 'reported'),
      description: json['description'] as String?,
      aiPriorityScore: _toInt(json['ai_priority_score']),
      timestamp: _toDateTime(
        json['timestamp'] ?? json['created_at'] ?? json['occurred_at'],
      ),
      reporterContact: json['reporter_contact'] as String?,
      mediaUrls: _toStringList(json['media_urls']),
      verified: verifiedVal,
      verifiedAt: json['verified_at'] != null
          ? _toDateTime(json['verified_at'])
          : null,
      resolvedAt: json['resolved_at'] != null
          ? _toDateTime(json['resolved_at'])
          : null,
      verifiedBy: json['verified_by'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'display_id': displayId,
    'title': title,
    'type': type,
    'location': location,
    'state': state,
    'district': district,
    'postcode': postcode,
    'lat': lat,
    'lng': lng,
    'severity': severity,
    'status': status,
    'affected_population': affectedPopulation,
    'field_verification': {'affected_population': populationState},
    'description': description,
    'ai_priority_score': aiPriorityScore,
    'timestamp': timestamp.toIso8601String(),
    'reporter_contact': reporterContact,
    'media_urls': mediaUrls,
    'verified': verified,
    'verified_at': verifiedAt?.toIso8601String(),
    'resolved_at': resolvedAt?.toIso8601String(),
    'verified_by': verifiedBy,
  };

  LocalIncident copyWith({
    String? id,
    String? displayId,
    String? title,
    String? type,
    String? location,
    String? state,
    String? district,
    String? postcode,
    double? lat,
    double? lng,
    String? severity,
    String? status,
    int? affectedPopulation,
    String? populationState,
    String? description,
    int? aiPriorityScore,
    DateTime? timestamp,
    String? reporterContact,
    List<String>? mediaUrls,
    bool? verified,
    DateTime? verifiedAt,
    DateTime? resolvedAt,
    String? verifiedBy,
  }) {
    return LocalIncident(
      id: id ?? this.id,
      displayId: displayId ?? this.displayId,
      title: title ?? this.title,
      type: type ?? this.type,
      location: location ?? this.location,
      state: state ?? this.state,
      district: district ?? this.district,
      postcode: postcode ?? this.postcode,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      severity: severity ?? this.severity,
      status: status ?? this.status,
      affectedPopulation: affectedPopulation ?? this.affectedPopulation,
      populationState: populationState ?? this.populationState,
      description: description ?? this.description,
      aiPriorityScore: aiPriorityScore ?? this.aiPriorityScore,
      timestamp: timestamp ?? this.timestamp,
      reporterContact: reporterContact ?? this.reporterContact,
      mediaUrls: mediaUrls ?? this.mediaUrls,
      verified: verified ?? this.verified,
      verifiedAt: verifiedAt ?? this.verifiedAt,
      resolvedAt: resolvedAt ?? this.resolvedAt,
      verifiedBy: verifiedBy ?? this.verifiedBy,
    );
  }

  static double? _toDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    return double.tryParse(value.toString());
  }

  static int? _toInt(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toInt();
    return int.tryParse(value.toString());
  }

  static DateTime _toDateTime(dynamic value) {
    if (value == null) return DateTime.now();
    return DateTime.tryParse(value.toString()) ?? DateTime.now();
  }

  static List<String> _toStringList(dynamic value) {
    if (value is List) {
      return value.map((e) => e.toString()).toList();
    }
    return const [];
  }
}
