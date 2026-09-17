class MapPoi {
  const MapPoi({
    required this.id,
    required this.name,
    required this.category,
    required this.lat,
    required this.lng,
    required this.status,
    this.capacityCurrent,
    this.capacityMax,
    this.contact,
    this.address,
  });

  final String id;
  final String name;
  final String category; // Shelter | Hospital | Logistics Hub | Road Closure
  final double lat;
  final double lng;
  final String status;
  final int? capacityCurrent;
  final int? capacityMax;
  final String? contact;
  final String? address;

  factory MapPoi.fromJson(Map<String, dynamic> json) {
    return MapPoi(
      id: (json['id'] ?? '').toString(),
      name: (json['name'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      lat: _toDouble(json['lat']) ?? 0.0,
      lng: _toDouble(json['lng']) ?? 0.0,
      status: (json['status'] ?? '').toString(),
      capacityCurrent: _toInt(json['capacity_current']),
      capacityMax: _toInt(json['capacity_max']),
      contact: json['contact'] as String?,
      address: json['address'] as String?,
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
}
