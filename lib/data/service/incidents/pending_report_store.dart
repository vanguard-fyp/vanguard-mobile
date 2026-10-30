import 'dart:convert';
import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A hazard report or help request that could not be sent (no connection),
/// waiting on the phone to be sent automatically once the connection returns.
class PendingReport {
  const PendingReport({
    required this.id,
    required this.payload,
    required this.mediaPaths,
    required this.createdAt,
    this.kind = kindIncident,
  });

  static const kindIncident = 'incident';
  static const kindAssistance = 'assistance';

  final String id;

  /// [kindIncident] (hazard report) or [kindAssistance] (help request / SOS).
  final String kind;

  /// The incident payload exactly as it would have been sent, including
  /// `occurred_at` (when the citizen reported it, Malaysia time); only
  /// `media_urls` is filled in at send time.
  final Map<String, dynamic> payload;

  /// Copies of the attached photos/videos in app storage.
  final List<String> mediaPaths;
  final DateTime createdAt;

  bool get isAssistance => kind == kindAssistance;

  String get title => isAssistance
      ? '${payload['request_type'] ?? 'Help'} request'
      : (payload['title'] ?? 'Hazard report').toString();

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind,
    'payload': payload,
    'media_paths': mediaPaths,
    // Epoch millis: an instant, independent of the phone's timezone.
    'created_at_ms': createdAt.millisecondsSinceEpoch,
  };

  static PendingReport fromJson(Map<String, dynamic> j) => PendingReport(
    id: j['id'] as String,
    kind: (j['kind'] as String?) ?? kindIncident,
    payload: Map<String, dynamic>.from(j['payload'] as Map),
    mediaPaths: [for (final m in j['media_paths'] as List) m.toString()],
    createdAt: DateTime.fromMillisecondsSinceEpoch(
      (j['created_at_ms'] as num).toInt(),
    ),
  );
}

/// On-device queue of [PendingReport]s (SharedPreferences + copied media).
class PendingReportStore {
  static const _key = 'pending_reports_v1';

  static Future<Directory> _mediaDir(String id) async {
    final root = await getApplicationSupportDirectory();
    return Directory(p.join(root.path, 'pending_reports', id));
  }

  Future<List<PendingReport>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key) ?? const [];
    return [for (final s in raw) ?_tryDecode(s)];
  }

  static PendingReport? _tryDecode(String s) {
    try {
      return PendingReport.fromJson(jsonDecode(s) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> _save(List<PendingReport> reports) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_key, [
      for (final r in reports) jsonEncode(r.toJson()),
    ]);
  }

  /// Queues [payload] with copies of [media] (the picker's temporary files
  /// may be cleared before the phone is back online).
  Future<PendingReport> add(
    Map<String, dynamic> payload,
    List<XFile> media, {
    String kind = PendingReport.kindIncident,
  }) async {
    final now = DateTime.now();
    final id = 'pending-${now.microsecondsSinceEpoch}';
    final dir = await _mediaDir(id);
    await dir.create(recursive: true);
    final paths = <String>[];
    for (var i = 0; i < media.length; i++) {
      final dest = p.join(dir.path, '${i}_${p.basename(media[i].path)}');
      await File(media[i].path).copy(dest);
      paths.add(dest);
    }
    final report = PendingReport(
      id: id,
      payload: payload,
      mediaPaths: paths,
      createdAt: now,
      kind: kind,
    );
    await _save([...await load(), report]);
    return report;
  }

  /// Drops [id] from the queue and deletes its media copies.
  Future<void> remove(String id) async {
    await _save([
      for (final r in await load())
        if (r.id != id) r,
    ]);
    try {
      final dir = await _mediaDir(id);
      if (await dir.exists()) await dir.delete(recursive: true);
    } catch (_) {}
  }
}
