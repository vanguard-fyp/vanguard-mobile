import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/core/config/app_config.dart';
import 'package:vanguard_mobile/data/model/announcement/announcement.dart';
import 'package:vanguard_mobile/data/service/interface/announcement/i_announcement_service.dart';

/// Pure data service for active announcements served by the Vanguard FastAPI
/// backend under `/api/v1`.
class AnnouncementService implements IAnnouncementService {
  AnnouncementService({http.Client? client})
    : _client = client ?? http.Client();

  final http.Client _client;

  /// Base URL sourced dynamically from AppConfig.
  String get _base => AppConfig.apiBaseUrl;

  static const Map<String, String> _jsonHeaders = {
    'Content-Type': 'application/json',
    'Accept': 'application/json',
  };

  /// `GET {base}/announcements?active=true`.
  ///
  /// Parses the response into a list of [Announcement]. The body may be a bare
  /// JSON list or an object wrapping the list under `data` or `announcements`.
  @override
  Future<List<Announcement>> fetchActive() async {
    final uri = Uri.parse('$_base/announcements')
        .replace(queryParameters: const {'active': 'true'});

    final response = await _client.get(uri, headers: _jsonHeaders);
    final code = response.statusCode;
    if (code < 200 || code >= 300) {
      throw Exception(
        'Failed to fetch announcements: HTTP $code — ${response.body}',
      );
    }

    return _parse(jsonDecode(response.body));
  }

  /// `POST {base}/notifications/warnings` — the token goes in the body.
  @override
  Future<List<Announcement>> fetchWarnings(String? deviceToken) async {
    if (deviceToken == null || deviceToken.isEmpty) return const [];
    final response = await _client
        .post(
          Uri.parse('$_base/notifications/warnings'),
          headers: _jsonHeaders,
          body: jsonEncode({'token': deviceToken}),
        )
        .timeout(const Duration(seconds: 8));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      return const []; // Warnings are extra; announcements still show.
    }
    return _parse(jsonDecode(response.body));
  }

  /// One event per change to the `announcements` table (insert, edit,
  /// withdraw). Nothing is emitted when Supabase is not configured.
  @override
  Stream<void> watchChanges() {
    late final StreamController<void> controller;
    RealtimeChannel? channel;
    controller = StreamController<void>(
      onListen: () {
        try {
          channel = Supabase.instance.client
              .channel('announcements_feed')
              .onPostgresChanges(
                event: PostgresChangeEvent.all,
                schema: 'public',
                table: 'announcements',
                callback: (_) {
                  if (!controller.isClosed) controller.add(null);
                },
              )
              .subscribe();
        } catch (_) {
          // Supabase not initialised: pull-to-refresh still works.
        }
      },
      onCancel: () async {
        await channel?.unsubscribe();
      },
    );
    return controller.stream;
  }

  List<Announcement> _parse(dynamic decoded) {
    return _extractList(decoded)
        .whereType<Map>()
        .map((e) => Announcement.fromJson(Map<String, dynamic>.from(e)))
        // Retracted in Public Communication: hidden from citizens.
        .where((a) => a.active)
        .toList();
  }

  List<dynamic> _extractList(dynamic decoded) {
    if (decoded is List) return decoded;
    if (decoded is Map) {
      final data = decoded['data'] ?? decoded['announcements'];
      if (data is List) return data;
    }
    return const [];
  }
}
