/// A citizen emergency assistance request (Rescue / Medical Assistance).
///
/// Distinct from an incident hazard report: this is a personal SOS that feeds
/// the web Rescue Operations queue. Persisted to the `assistance_requests`
/// table via `POST /incidents/assistance-requests`.
class AssistanceRequest {
  const AssistanceRequest({
    required this.id,
    this.displayId,
    required this.requestType,
    this.disasterType,
    required this.description,
    required this.location,
    this.lat,
    this.lng,
    this.peopleAffected = 1,
    this.mediaUrls = const [],
    this.status = 'Pending',
    this.priority = 'High',
    this.reporterContact,
    this.linkedIncidentId,
    this.createdAt,
  });

  final String id;
  final String? displayId;

  /// 'Rescue' | 'Medical Assistance' | 'Other'.
  final String requestType;
  final String? disasterType;
  final String description;
  final String location;
  final double? lat;
  final double? lng;
  final int peopleAffected;
  final List<String> mediaUrls;
  final String status;
  final String priority;
  final String? reporterContact;
  final String? linkedIncidentId;
  final DateTime? createdAt;

  factory AssistanceRequest.fromJson(Map<String, dynamic> json) {
    double? toD(dynamic v) =>
        v == null ? null : (v is num ? v.toDouble() : double.tryParse('$v'));

    List<String> parseMedia(dynamic raw) {
      if (raw is List) {
        return raw.map((e) => e.toString()).where((e) => e.isNotEmpty).toList();
      }
      if (raw is String && raw.isNotEmpty) {
        if (raw.startsWith('{') && raw.endsWith('}')) {
          // Postgres array literal format "{url1,url2}"
          return raw
              .substring(1, raw.length - 1)
              .split(',')
              .map((e) => e.replaceAll('"', '').trim())
              .where((e) => e.isNotEmpty)
              .toList();
        }
        return [raw];
      }
      return const [];
    }

    return AssistanceRequest(
      id: (json['id'] ?? '').toString(),
      displayId: (json['displayId'] ?? json['display_id'])?.toString(),
      requestType:
          (json['requestType'] ?? json['request_type'] ?? 'Rescue').toString(),
      disasterType: (json['disasterType'] ?? json['disaster_type'])?.toString(),
      description: (json['description'] ?? '').toString(),
      location: (json['location'] ?? '').toString(),
      lat: toD(json['lat']),
      lng: toD(json['lng']),
      peopleAffected:
          (json['peopleAffected'] ?? json['people_affected'] ?? 1) is num
          ? (json['peopleAffected'] ?? json['people_affected'] ?? 1).toInt()
          : 1,
      mediaUrls: parseMedia(json['mediaUrls'] ?? json['media_urls'] ?? json['media_url']),
      status: (json['status'] ?? 'Pending').toString(),
      priority: (json['priority'] ?? 'High').toString(),
      reporterContact:
          (json['reporterContact'] ?? json['reporter_contact'])?.toString(),
      linkedIncidentId:
          (json['linkedIncidentId'] ?? json['linked_incident_id'])?.toString(),
      createdAt: DateTime.tryParse(
        (json['createdAt'] ?? json['created_at'] ?? '').toString(),
      ),
    );
  }
}
