class LocalIncident {
  const LocalIncident({
    required this.id,
    required this.displayId,
    required this.title,
    required this.type,
    required this.location,
    this.state,
    this.district,
    this.lat,
    this.lng,
    required this.severity,
    required this.status,
    this.affectedPopulation,
    this.description,
    this.aiPriorityScore,
    required this.timestamp,
    this.reporterContact,
    this.mediaUrls = const [],
  });

  final String id;
  final String displayId;
  final String title;
  final String type; // Flood | Flash Flood | Landslide | …
  final String location;
  final String? state;
  final String? district;
  final double? lat;
  final double? lng;
  final String severity; // Critical | High | Medium | Low
  final String status; // Active | Pending | Responding | Resolved | Rejected
  final int? affectedPopulation;
  final String? description;
  final int? aiPriorityScore; // 0–100
  final DateTime timestamp;
  final String? reporterContact;
  final List<String> mediaUrls;

  factory LocalIncident.fromJson(Map<String, dynamic> json) {
    return LocalIncident(
      id: (json['id'] ?? '').toString(),
      displayId: (json['display_id'] ?? json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      type: (json['type'] ?? '').toString(),
      location: (json['location'] ?? '').toString(),
      state: json['state'] as String?,
      district: json['district'] as String?,
      lat: _toDouble(json['lat']),
      lng: _toDouble(json['lng']),
      severity: (json['severity'] ?? '').toString(),
      status: (json['status'] ?? '').toString(),
      affectedPopulation: _toInt(json['affected_population']),
      description: json['description'] as String?,
      aiPriorityScore: _toInt(json['ai_priority_score']),
      timestamp: _toDateTime(json['timestamp'] ?? json['created_at']),
      reporterContact: json['reporter_contact'] as String?,
      mediaUrls: _toStringList(json['media_urls']),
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
    'lat': lat,
    'lng': lng,
    'severity': severity,
    'status': status,
    'affected_population': affectedPopulation,
    'description': description,
    'ai_priority_score': aiPriorityScore,
    'timestamp': timestamp.toIso8601String(),
    'reporter_contact': reporterContact,
    'media_urls': mediaUrls,
  };

  LocalIncident copyWith({
    String? id,
    String? displayId,
    String? title,
    String? type,
    String? location,
    String? state,
    String? district,
    double? lat,
    double? lng,
    String? severity,
    String? status,
    int? affectedPopulation,
    String? description,
    int? aiPriorityScore,
    DateTime? timestamp,
    String? reporterContact,
    List<String>? mediaUrls,
  }) {
    return LocalIncident(
      id: id ?? this.id,
      displayId: displayId ?? this.displayId,
      title: title ?? this.title,
      type: type ?? this.type,
      location: location ?? this.location,
      state: state ?? this.state,
      district: district ?? this.district,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      severity: severity ?? this.severity,
      status: status ?? this.status,
      affectedPopulation: affectedPopulation ?? this.affectedPopulation,
      description: description ?? this.description,
      aiPriorityScore: aiPriorityScore ?? this.aiPriorityScore,
      timestamp: timestamp ?? this.timestamp,
      reporterContact: reporterContact ?? this.reporterContact,
      mediaUrls: mediaUrls ?? this.mediaUrls,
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
