import 'dart:io' show Platform;
import 'dart:ui' show Color;

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:vanguard_mobile/data/model/iot/sensor_alert_packet.dart';
import 'package:vanguard_mobile/data/service/notification/firebase_messaging_service.dart';

/// Raises the flood alarm as a local notification, which needs no network.
class FloodAlarmNotifier {
  static const _notificationIdBase = 7000;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails(
      'flood_sensor_alarm',
      'Flood Sensor Alarm',
      channelDescription: 'Alarms from flood sensors within Bluetooth range.',
      importance: Importance.max,
      priority: Priority.max,
      category: AndroidNotificationCategory.alarm,
      playSound: true,
      enableVibration: true,
      icon: '@drawable/ic_stat_vanguard',
      color: Color(0xFFD32F2F),
      largeIcon: DrawableResourceAndroidBitmap('ic_notification_large'),
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentSound: true,
      interruptionLevel: InterruptionLevel.timeSensitive,
    ),
  );

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  /// Asks to show notifications. Without this the alarm can't appear, even if
  /// Firebase never got as far as asking.
  Future<void> prepare() async {
    await FirebaseMessagingService().ensureLocalNotifications();
    if (Platform.isAndroid) await Permission.notification.request();
  }

  Future<void> showCritical(SensorAlertPacket packet) => _plugin.show(
    id: _notificationIdBase + packet.nodeId,
    title: 'Flood alarm: sensor ${packet.nodeId}',
    body:
        'Water level is critical at ${(packet.levelMm / 10).toStringAsFixed(1)} cm. '
        'Move to higher ground now.',
    notificationDetails: _details,
  );
}
