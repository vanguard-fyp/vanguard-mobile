import 'package:supabase_flutter/supabase_flutter.dart';

class DisasterAlertService {
  final _supabase = Supabase.instance.client;

  /// Send a disaster alert to all users
  Future<Map<String, dynamic>> sendDisasterAlert({
    required String title,
    required String message,
    required String severity, // low, medium, high, critical
    required String alertType, // earthquake, flood, fire, etc.
    double? latitude,
    double? longitude,
    double? radiusKm,
  }) async {
    try {
      final body = {
        'title': title,
        'message': message,
        'severity': severity,
        'alert_type': alertType,
        'latitude': ?latitude,
        'longitude': ?longitude,
        'radius_km': radiusKm ?? 10,
      };

      final response = await _supabase.functions.invoke(
        'send-disaster-alert',
        body: body,
      );

      if (response.status == 200) {
        return {'success': true, 'data': response.data};
      } else {
        return {
          'success': false,
          'error': response.data?.toString() ?? 'Failed to send alert',
        };
      }
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Send notification to specific users
  Future<Map<String, dynamic>> sendTargetedNotification({
    required String title,
    required String message,
    List<String>? userIds,
    List<String>? fcmTokens,
    Map<String, String>? data,
  }) async {
    try {
      if ((userIds == null || userIds.isEmpty) &&
          (fcmTokens == null || fcmTokens.isEmpty)) {
        return {
          'success': false,
          'error': 'Must specify either userIds or fcmTokens',
        };
      }

      final body = {
        'title': title,
        'message': message,
        if (userIds != null && userIds.isNotEmpty) 'user_ids': userIds,
        if (fcmTokens != null && fcmTokens.isNotEmpty) 'fcm_tokens': fcmTokens,
        'data': ?data,
      };

      final response = await _supabase.functions.invoke(
        'send-targeted-notification',
        body: body,
      );

      if (response.status == 200) {
        return {'success': true, 'data': response.data};
      } else {
        return {
          'success': false,
          'error': response.data?.toString() ?? 'Failed to send notification',
        };
      }
    } catch (e) {
      return {'success': false, 'error': e.toString()};
    }
  }

  /// Get all active disaster alerts
  Future<List<Map<String, dynamic>>> getActiveAlerts() async {
    try {
      final response = await _supabase
          .from('disaster_alerts')
          .select()
          .eq('is_active', true)
          .order('created_at', ascending: false);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// Get notification logs for current user
  Future<List<Map<String, dynamic>>> getMyNotificationLogs() async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return [];

      final response = await _supabase
          .from('notification_logs')
          .select('*, disaster_alerts(*)')
          .eq('user_id', userId)
          .order('sent_at', ascending: false)
          .limit(50);

      return List<Map<String, dynamic>>.from(response);
    } catch (e) {
      return [];
    }
  }

  /// Stream active alerts in real-time
  Stream<List<Map<String, dynamic>>> streamActiveAlerts() {
    return _supabase
        .from('disaster_alerts')
        .stream(primaryKey: ['id'])
        .eq('is_active', true)
        .order('created_at', ascending: false);
  }
}
