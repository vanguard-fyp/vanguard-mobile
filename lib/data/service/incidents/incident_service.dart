import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/core/config/app_config.dart';
import 'package:vanguard_mobile/data/model/incidents/local_incident.dart';
import 'package:vanguard_mobile/data/model/incidents/assistance_request.dart';

/// Thrown when the backend rejects a citizen submission because the same
/// disaster has already been reported by this citizen (HTTP 409).
class DuplicateReportException implements Exception {
  const DuplicateReportException(this.message, {this.reference});

  /// User-facing message, e.g. "This disaster has already been reported."
  final String message;

  /// Public id of the existing report (e.g. INC-2026-001), when available.
  final String? reference;

  @override
  String toString() => message;
}

/// Data service for local (citizen / authority) incidents served by the
/// Vanguard FastAPI backend under `/api/v1`.
///
/// This is a pure API client — there is no mock data and no fabricated
/// success. Failures surface as thrown exceptions so the UI reflects reality.
class IncidentService {
  IncidentService({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  /// Base URL sourced dynamically from AppConfig.
  String get _base => AppConfig.apiBaseUrl;

  /// JSON headers plus the Supabase access token (when signed in) so the
  /// backend can attribute the report to the authenticated citizen.
  Map<String, String> get _headers {
    final headers = <String, String>{
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    };
    try {
      final token = Supabase.instance.client.auth.currentSession?.accessToken;
      if (token != null && token.isNotEmpty) {
        headers['Authorization'] = 'Bearer $token';
      }
    } catch (_) {
      // Supabase not initialized — proceed without auth header.
    }
    return headers;
  }

  /// `GET {base}/incidents` (optionally `?status={statusFilter}`).
  Future<List<LocalIncident>> fetchAll({String? statusFilter}) async {
    if (_base.isEmpty) {
      throw Exception('API_BASE_URL is not configured.');
    }
    final query = (statusFilter != null && statusFilter.isNotEmpty)
        ? {'status': statusFilter}
        : null;
    final response = await _client
        .get(_uri('/incidents', query), headers: _headers)
        .timeout(const Duration(seconds: 8));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Failed to load incidents: HTTP ${response.statusCode}');
    }
    return _extractList(jsonDecode(response.body))
        .whereType<Map>()
        .map((e) => LocalIncident.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  /// `GET {base}/incidents/{id}`.
  Future<LocalIncident> fetchById(String id) async {
    if (_base.isEmpty) {
      throw Exception('API_BASE_URL is not configured.');
    }
    final response = await _client
        .get(_uri('/incidents/$id'), headers: _headers)
        .timeout(const Duration(seconds: 8));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Failed to load incident $id: HTTP ${response.statusCode}',
      );
    }
    return LocalIncident.fromJson(_extractObject(jsonDecode(response.body)));
  }

  /// `POST {base}/incidents` with a JSON [payload].
  ///
  /// Throws [DuplicateReportException] on HTTP 409 (the citizen already
  /// reported this disaster), and a generic [Exception] on any other failure —
  /// no mock/local fallback, so the report is only "submitted" when the backend
  /// actually persisted it.
  Future<LocalIncident> createIncident(Map<String, dynamic> payload) async {
    if (_base.isEmpty) {
      throw Exception('API_BASE_URL is not configured.');
    }
    final body = Map<String, dynamic>.from(payload)
      ..['source'] = 'Citizen Report';

    final response = await _client
        .post(_uri('/incidents'), headers: _headers, body: jsonEncode(body))
        .timeout(const Duration(seconds: 10));

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return LocalIncident.fromJson(_extractObject(jsonDecode(response.body)));
    }
    if (response.statusCode == 409) {
      throw _duplicateFromResponse(response.body);
    }
    throw Exception(
      'Failed to submit report: HTTP ${response.statusCode} — ${response.body}',
    );
  }

  /// `GET {base}/incidents/assistance-requests?reporter_contact={contact}` —
  /// fetches all assistance requests submitted by this citizen. Returns an
  /// empty list when the API is unreachable rather than throwing.
  Future<List<AssistanceRequest>> fetchMyAssistanceRequests(
    String reporterContact,
  ) async {
    if (_base.isEmpty) return const [];
    try {
      final response = await _client
          .get(
            _uri('/incidents/assistance-requests', {
              if (reporterContact.isNotEmpty && reporterContact != 'anonymous')
                'reporter_contact': reporterContact,
            }),
            headers: _headers,
          )
          .timeout(const Duration(seconds: 8));
      if (response.statusCode < 200 || response.statusCode >= 300) {
        return const [];
      }
      final list = _extractList(jsonDecode(response.body));
      return list
          .whereType<Map>()
          .map((e) => AssistanceRequest.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// `POST {base}/incidents/assistance-requests` — submits a citizen emergency
  /// Rescue / Medical assistance request. Returns the public display id
  /// (e.g. SOS-2026-001) on success. Throws on failure (no local fallback).
  Future<String> createAssistanceRequest(Map<String, dynamic> payload) async {
    if (_base.isEmpty) {
      throw Exception('API_BASE_URL is not configured.');
    }
    final response = await _client
        .post(
          _uri('/incidents/assistance-requests'),
          headers: _headers,
          body: jsonEncode(payload),
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Failed to send emergency request: HTTP ${response.statusCode} — ${response.body}',
      );
    }
    final decoded = _extractObject(jsonDecode(response.body));
    return (decoded['displayId'] ??
            decoded['display_id'] ??
            decoded['id'] ??
            '')
        .toString();
  }

  /// `PATCH {base}/incidents/assistance-requests/{id}/status` — moves a request
  /// to a new status (e.g. `Cancelled` when the citizen marks themselves
  /// safe). [requestId] may be the internal id or the SOS-YYYY-NNN display id.
  Future<void> updateAssistanceStatus(String requestId, String status) async {
    if (_base.isEmpty) {
      throw Exception('API_BASE_URL is not configured.');
    }
    final response = await _client
        .patch(
          _uri('/incidents/assistance-requests/$requestId/status'),
          headers: _headers,
          body: jsonEncode({'status': status}),
        )
        .timeout(const Duration(seconds: 10));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception(
        'Failed to update request: HTTP ${response.statusCode} — ${response.body}',
      );
    }
  }

  DuplicateReportException _duplicateFromResponse(String rawBody) {
    const fallback = 'This disaster has already been reported.';
    try {
      final decoded = jsonDecode(rawBody);
      final detail = (decoded is Map) ? decoded['detail'] : decoded;
      if (detail is Map) {
        final msg = (detail['message'] ?? fallback).toString();
        final ref =
            detail['reference']?.toString() ??
            detail['existing_display_id']?.toString();
        return DuplicateReportException(msg, reference: ref);
      }
      if (detail is String && detail.trim().isNotEmpty) {
        return DuplicateReportException(detail);
      }
    } catch (_) {
      // fall through
    }
    return const DuplicateReportException(fallback);
  }

  // ── Private helpers ─────────────────────────────────────────────────────

  Uri _uri(String path, [Map<String, String>? query]) {
    final base = Uri.parse('$_base$path');
    if (query == null || query.isEmpty) return base;
    return base.replace(queryParameters: {...base.queryParameters, ...query});
  }

  List<dynamic> _extractList(dynamic decoded) {
    if (decoded is List) return decoded;
    if (decoded is Map) {
      final data = decoded['data'] ?? decoded['incidents'];
      if (data is List) return data;
    }
    return const [];
  }

  Map<String, dynamic> _extractObject(dynamic decoded) {
    if (decoded is Map) {
      final wrapped = decoded['data'] ?? decoded['incident'];
      if (wrapped is Map) return Map<String, dynamic>.from(wrapped);
      return Map<String, dynamic>.from(decoded);
    }
    throw Exception('Unexpected response shape: expected a JSON object.');
  }
}
