import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;
import 'dart:ui' show Color;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/core/config/app_config.dart';
import 'package:vanguard_mobile/core/utils/ai_markdown.dart';

// Top-level function for background message handling
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp();
}

class FirebaseMessagingService {
  static final FirebaseMessagingService _instance =
      FirebaseMessagingService._internal();
  factory FirebaseMessagingService() => _instance;
  FirebaseMessagingService._internal();

  late final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  bool _localNotificationsReady = false;

  String? _fcmToken;
  String? get fcmToken => _fcmToken;

  // Last successful registration with the backend. Area alerts only reach a
  // token whose registration carried a position, so a token registered before
  // location was allowed (e.g. right after a fresh install) is re-sent once
  // permission exists.
  DateTime? _registeredAt;
  bool _registeredWithPosition = false;
  bool _registering = false;
  AppLifecycleListener? _lifecycle;

  /// How often a registration is refreshed anyway (keeps the area current).
  static const registrationMaxAge = Duration(hours: 6);

  /// Whether the device token should be sent to the backend again.
  ///
  /// * never registered → yes
  /// * registered without a position, and location is now allowed → yes
  /// * registered more than [registrationMaxAge] ago → yes
  @visibleForTesting
  static bool shouldRefreshRegistration({
    required DateTime? registeredAt,
    required bool registeredWithPosition,
    required bool locationAllowed,
    required DateTime now,
  }) {
    if (registeredAt == null) return true;
    if (!registeredWithPosition && locationAllowed) return true;
    return now.difference(registeredAt) >= registrationMaxAge;
  }

  void Function(Map<String, dynamic> data)? _onOpen;
  Map<String, dynamic>? _pendingOpen;

  set onOpen(void Function(Map<String, dynamic> data) handler) {
    _onOpen = handler;
    final pending = _pendingOpen;
    _pendingOpen = null;
    if (pending != null) handler(pending);
  }

  void _open(Map<String, dynamic> data) {
    final handler = _onOpen;
    if (handler == null) {
      _pendingOpen = data;
    } else {
      handler(data);
    }
  }

  /// Initializes notification permission and foreground presentation only.
  Future<void> initialize() async {
    try {
      // Request permission for iOS
      NotificationSettings settings = await _firebaseMessaging
          .requestPermission(
            alert: true,
            badge: true,
            sound: true,
            provisional: false,
          );

      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        // Set foreground notification presentation options for iOS
        await _firebaseMessaging.setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );

        // Initialize local notifications
        await ensureLocalNotifications();

        // Get FCM token
        _fcmToken = await _firebaseMessaging.getToken();

        // Listen for token refresh
        _firebaseMessaging.onTokenRefresh.listen((newToken) {
          _fcmToken = newToken;
          registerTokenWithBackend();
        });

        // Back in the foreground: after a permission dialog, returning from
        // Settings, or a long time in the background. Re-registers when the
        // area is missing or stale, so a fresh install gets area alerts as
        // soon as location is allowed.
        _lifecycle ??= AppLifecycleListener(
          onResume: () => unawaited(refreshRegistrationIfNeeded()),
        );

        // Sign-in / sign-out: re-register so the token follows the account
        // (a signed-out device still gets area alerts).
        try {
          Supabase.instance.client.auth.onAuthStateChange.listen((event) {
            final e = event.event;
            if (e == AuthChangeEvent.signedIn ||
                e == AuthChangeEvent.signedOut) {
              registerTokenWithBackend();
            }
          });
        } catch (_) {
          // Supabase not configured — the launch registration still runs.
        }

        // Handle foreground messages
        FirebaseMessaging.onMessage.listen((RemoteMessage message) {
          _handleForegroundMessage(message);
        });

        // Handle notification taps when app is in background
        FirebaseMessaging.onMessageOpenedApp.listen((RemoteMessage message) {
          _handleNotificationTap(message);
        });

        // Check if app was opened from a notification
        RemoteMessage? initialMessage = await _firebaseMessaging
            .getInitialMessage();
        if (initialMessage != null) {
          _handleNotificationTap(initialMessage);
        }
      } else {}
    } catch (e) {}
  }

  /// Sets up local notifications once. Alerts that don't depend on Firebase,
  /// like the flood sensor alarm, call this too.
  Future<void> ensureLocalNotifications() async {
    if (_localNotificationsReady) return;
    await _initializeLocalNotifications();
    _localNotificationsReady = true;
  }

  /// Initialize local notifications for foreground display
  Future<void> _initializeLocalNotifications() async {
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@drawable/ic_stat_vanguard');

    const DarwinInitializationSettings iosSettings =
        DarwinInitializationSettings(
          requestAlertPermission: true,
          requestBadgePermission: true,
          requestSoundPermission: true,
        );

    const InitializationSettings initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _localNotifications.initialize(
      settings: initSettings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        // Handle notification tap
        if (response.payload != null) {
          _handleLocalNotificationTap(response.payload!);
        }
      },
    );

    // Create notification channel for Android
    const AndroidNotificationChannel channel = AndroidNotificationChannel(
      'disaster_alerts', // id
      'Disaster Alerts', // name
      description: 'Critical disaster alert notifications',
      importance: Importance.high,
      playSound: true,
      enableVibration: true,
    );

    await _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(channel);
  }

  /// Handle foreground messages
  void _handleForegroundMessage(RemoteMessage message) {
    // Show local notification when app is in foreground
    _showLocalNotification(message);
    _arrivals.add(null);
  }

  final StreamController<void> _arrivals = StreamController<void>.broadcast();

  /// Fires when a push arrives while the app is open (lists refresh on it).
  Stream<void> get arrivals => _arrivals.stream;

  /// Show local notification
  Future<void> _showLocalNotification(RemoteMessage message) async {
    const AndroidNotificationDetails androidDetails =
        AndroidNotificationDetails(
          'disaster_alerts',
          'Disaster Alerts',
          channelDescription: 'Critical disaster alert notifications',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
          icon: '@drawable/ic_stat_vanguard',
          color: Color(0xFF1565D8),
          largeIcon: DrawableResourceAndroidBitmap('ic_notification_large'),
          ticker: 'Disaster Alert',
        );

    const DarwinNotificationDetails iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      sound: 'default',
    );

    const NotificationDetails notificationDetails = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    try {
      await _localNotifications.show(
        id: message.hashCode,
        title: AiMarkdown.plain(
          message.notification?.title ?? 'Disaster Alert',
        ),
        body: AiMarkdown.plain(
          message.notification?.body ?? 'New alert received',
        ),
        notificationDetails: notificationDetails,
        payload: jsonEncode(message.data),
      );
    } catch (e) {
      // Logged, not swallowed: a failure here means a foreground alert was lost.
      debugPrint('[Push] could not show foreground notification: $e');
    }
  }

  /// Handle notification tap when app is in background
  void _handleNotificationTap(RemoteMessage message) {
    _open(Map<String, dynamic>.from(message.data));
  }

  /// Handle local notification tap
  void _handleLocalNotificationTap(String payload) {
    try {
      final data = jsonDecode(payload);
      if (data is Map) _open(Map<String, dynamic>.from(data));
    } catch (_) {}
  }

  Future<bool> _locationAllowed() async {
    try {
      final permission = await Geolocator.checkPermission();
      return permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse;
    } catch (_) {
      return false;
    }
  }

  /// Re-sends the token when [shouldRefreshRegistration] says so. Cheap to
  /// call often (it only checks the permission), e.g. on every app resume.
  Future<void> refreshRegistrationIfNeeded() async {
    if (_registering || _fcmToken == null) return;
    final refresh = shouldRefreshRegistration(
      registeredAt: _registeredAt,
      registeredWithPosition: _registeredWithPosition,
      locationAllowed: await _locationAllowed(),
      now: DateTime.now(),
    );
    if (refresh) await registerTokenWithBackend();
  }

  /// The device's position, only when the citizen already allowed location
  /// (never prompts here). The backend uses it to target area alerts.
  Future<Position?> _consentedPosition() async {
    try {
      if (!await _locationAllowed()) return null;
      return await Geolocator.getLastKnownPosition() ??
          await Geolocator.getCurrentPosition(
            locationSettings: const LocationSettings(
              accuracy: LocationAccuracy.medium,
              timeLimit: Duration(seconds: 8),
            ),
          );
    } catch (_) {
      return null;
    }
  }

  /// Persists the current FCM token to the Vanguard API so the disaster-alert
  /// fan-out can target this device. Best-effort; failures are non-fatal.
  Future<void> registerTokenWithBackend() async {
    final token = _fcmToken;
    if (token == null || token.isEmpty || _registering) return;

    final base = AppConfig.apiBaseUrl;
    if (base.isEmpty) return;
    _registering = true;
    try {
      await _register(token, base);
    } finally {
      _registering = false;
    }
  }

  Future<void> _register(String token, String base) async {
    String platform = 'android';
    try {
      if (Platform.isIOS) platform = 'ios';
    } catch (_) {
      // Platform not available (e.g. web) — default to android.
    }

    // The backend links the device to whoever this token proves the caller is.
    String? accessToken;
    try {
      accessToken = Supabase.instance.client.auth.currentSession?.accessToken;
    } catch (_) {
      accessToken = null;
    }

    // Without a position the backend keeps the device's last known area.
    final position = await _consentedPosition();

    try {
      final response = await http
          .post(
            Uri.parse('$base/notifications/register-device'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
              if (accessToken != null) 'Authorization': 'Bearer $accessToken',
            },
            body: jsonEncode({
              'token': token,
              'platform': platform,
              'lat': ?position?.latitude,
              'lng': ?position?.longitude,
            }),
          )
          .timeout(const Duration(seconds: 5));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        _registeredAt = DateTime.now();
        _registeredWithPosition = position != null;
      }
    } catch (e) {
      // Non-fatal: retried on the next resume, launch or token refresh.
    }
  }

  /// Deletes the locally registered FCM token on logout.
  Future<void> deleteToken() async {
    try {
      await _firebaseMessaging.deleteToken();
      _fcmToken = null;
    } catch (e) {}
  }

  /// Subscribe to topic
  Future<void> subscribeToTopic(String topic) async {
    try {
      await _firebaseMessaging.subscribeToTopic(topic);
    } catch (e) {}
  }

  /// Unsubscribe from topic
  Future<void> unsubscribeFromTopic(String topic) async {
    try {
      await _firebaseMessaging.unsubscribeFromTopic(topic);
    } catch (e) {}
  }
}
