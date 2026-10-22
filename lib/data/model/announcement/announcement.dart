class Announcement {
  const Announcement({
    required this.id,
    required this.title,
    required this.category,
    required this.severity,
    required this.content,
    required this.timestamp,
    required this.active,
    this.isAdvisory = false,
  });

  final String id;
  final String title;
  final String category; // e.g. "Warning", "Advisory"
  final String severity; // Critical | High | Medium | Low
  final String content;
  final DateTime timestamp;
  final bool active;

  /// An AI early warning (a prediction), not an official order.
  final bool isAdvisory;

  factory Announcement.fromJson(Map<String, dynamic> json) {
    return Announcement(
      id: (json['id'] ?? '').toString(),
      title: (json['title'] ?? '').toString(),
      category: (json['category'] ?? '').toString(),
      severity: (json['severity'] ?? '').toString(),
      content: (json['content'] ?? '').toString(),
      timestamp: _toDateTime(
        json['timestamp'] ?? json['issued_at'] ?? json['created_at'],
      ),
      active: json['active'] as bool? ?? true,
      isAdvisory: json['is_advisory'] as bool? ?? false,
    );
  }

  static DateTime _toDateTime(dynamic value) {
    if (value == null) return DateTime.now();
    return DateTime.tryParse(value.toString())?.toLocal() ?? DateTime.now();
  }
}
