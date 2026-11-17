import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vanguard_mobile/data/service/notification/firebase_messaging_service.dart';
import 'package:vanguard_mobile/data/service/auth/supabase_api_service.dart';
import 'package:vanguard_mobile/core/config/app_data_mode.dart';
import 'package:vanguard_mobile/core/router.dart';
import 'package:vanguard_mobile/core/theme/theme.dart';
import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/domain/emergency_contact/emergency_contacts_cubit.dart';
import 'package:vanguard_mobile/domain/emergency_contact/nearby_contacts_cubit.dart';
import 'package:vanguard_mobile/data/service/emergency_contact/emergency_contact_service.dart';
import 'package:vanguard_mobile/data/service/emergency_contact/overpass_nearby_service.dart';
import 'package:vanguard_mobile/data/service/location/location_service.dart';
import 'package:vanguard_mobile/domain/location/location_cubit.dart';
import 'package:vanguard_mobile/domain/weather/weather_cubit.dart';
import 'package:vanguard_mobile/data/service/weather/weather_service.dart';
import 'package:vanguard_mobile/domain/theme/theme_cubit.dart';
import 'package:vanguard_mobile/domain/ai_voice/ai_voice_assistant_provider.dart';
import 'package:vanguard_mobile/domain/matching/matching_cubit.dart';
import 'package:vanguard_mobile/domain/disaster/gdacs_cubit.dart';
import 'package:vanguard_mobile/data/service/incidents/gdacs_service.dart';
import 'package:vanguard_mobile/data/service/matching/matching_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:vanguard_mobile/core/sos_shortcut.dart';
import 'package:vanguard_mobile/data/service/announcement/announcement_service.dart';
import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';
import 'package:vanguard_mobile/data/service/notification/media_upload_service.dart';
import 'package:vanguard_mobile/data/service/map/map_overlay_service.dart';
import 'package:vanguard_mobile/domain/map/map_data_cubit.dart';
import 'package:vanguard_mobile/domain/announcement/announcement_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/incident_feed_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/incident_reporter_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/insight_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/my_reports_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/pending_reports_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/predictions_cubit.dart';
import 'package:vanguard_mobile/data/service/incidents/prediction_service.dart';
import 'package:vanguard_mobile/data/service/incidents/insight_service.dart';
import 'package:vanguard_mobile/data/service/edge_ai/edge_ai_service.dart';
import 'package:vanguard_mobile/data/service/edge_ai/guide_knowledge_service.dart';
import 'package:vanguard_mobile/data/service/map/offline_tile_cache.dart';
import 'package:vanguard_mobile/data/service/iot/ble_alert_scanner.dart';
import 'package:vanguard_mobile/data/service/iot/flood_alarm_notifier.dart';
import 'package:vanguard_mobile/data/service/iot/sos_relay_service.dart';
import 'package:vanguard_mobile/domain/iot/flood_sensor_cubit.dart';
import 'package:vanguard_mobile/domain/iot/sos_relay_cubit.dart';
import 'package:vanguard_mobile/domain/edge_ai/edge_ai_cubit.dart';

import 'package:vanguard_mobile/core/config/app_config.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await AppConfig.initialize();

  // On-device AI engine
  await EdgeAiService.instance.initialize();

  // Map tiles seen online are kept for offline use.
  await OfflineTileCache.initialize();

  final prefs = await SharedPreferences.getInstance();
  const integrationTest = bool.fromEnvironment('INTEGRATION_TEST');
  final dataMode = AppConfig.dataMode;

  // Initialize Supabase whenever credentials are present — the app now runs
  // against live backends, so this is decoupled from AppDataMode.
  final supabaseBootstrap = SupabaseApiService();
  if (supabaseBootstrap.isConfigured) {
    try {
      await supabaseBootstrap.initializeSupabase();
    } catch (e) {
      //
    }
  }

  // Initialize Firebase + push messaging (best-effort).
  try {
    if (integrationTest) {
      throw StateError(
        'Push delivery is disabled in the isolated integration profile.',
      );
    }
    await Firebase.initializeApp();
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
    await FirebaseMessagingService().initialize();
    await FirebaseMessagingService().registerTokenWithBackend();
  } catch (e) {
    // Firebase not configured on this platform/build — non-fatal.
  }

  final authCubit = AuthCubit(dataMode);
  final router = createRouter(authCubit);
  final floodSensorCubit = FloodSensorCubit(
    BleAlertScanner(),
    FloodAlarmNotifier(),
    prefs,
  )..restore();
  final sosRelayCubit = SosRelayCubit(SosRelayService(), floodSensorCubit);
  SosShortcut.init(onChosen: () => router.go('/home'));
  FirebaseMessagingService().onOpen = (data) {
    WidgetsBinding.instance
      ..addPostFrameCallback((_) => openPushTarget(router, data))
      ..scheduleFrame();
  };
  runApp(
    MyApp(
      preferences: prefs,
      dataMode: dataMode,
      authCubit: authCubit,
      floodSensorCubit: floodSensorCubit,
      sosRelayCubit: sosRelayCubit,
      router: router,
    ),
  );
}

/// Announcements and AI warnings both open in Notifications, expanded.
void openPushTarget(GoRouter router, Map<String, dynamic> data) {
  final id = switch (data['type']) {
    'announcement' => data['id']?.toString(),
    'prediction' => data['job_id'] == null ? null : 'push:${data['job_id']}',
    _ => null,
  };
  router.push(
    id == null
        ? '/notifications'
        : Uri(
            path: '/notifications',
            queryParameters: {'focus': id},
          ).toString(),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({
    super.key,
    required this.preferences,
    required this.dataMode,
    required this.authCubit,
    required this.floodSensorCubit,
    required this.sosRelayCubit,
    required this.router,
  });

  final SharedPreferences preferences;
  final AppDataMode dataMode;
  final AuthCubit authCubit;
  final FloodSensorCubit floodSensorCubit;
  final SosRelayCubit sosRelayCubit;
  final GoRouter router;

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthCubit, AuthState>(
      bloc: authCubit,
      buildWhen: (before, after) => before.user?.id != after.user?.id,
      builder: (_, account) => MultiBlocProvider(
        key: ValueKey(account.user?.id),
        providers: [
          BlocProvider(create: (_) => ThemeCubit(preferences)),
          BlocProvider(create: (_) => HomeCubit()),
          BlocProvider.value(value: authCubit),
          BlocProvider.value(value: floodSensorCubit),
          BlocProvider.value(value: sosRelayCubit),
          BlocProvider(
            create: (_) =>
                EmergencyContactsCubit(EmergencyContactService())
                  ..loadContacts(),
          ),
          BlocProvider(
            create: (_) =>
                NearbyContactsCubit(OverpassNearbyService())..loadNearby(),
          ),
          // Offline AI pack: downloads only after the user opts in (Profile).
          BlocProvider(
            lazy: false,
            create: (_) => EdgeAiCubit(
              EdgeAiService.instance,
              GuideKnowledgeService.instance,
            )..refresh(),
          ),
          BlocProvider(
            create: (ctx) => AIAssistantCubit(
              offlineReady: () => ctx.read<EdgeAiCubit>().state.isReady,
            ),
          ),
          BlocProvider(create: (_) => LocationCubit(LocationService())..load()),
          BlocProvider(
            create: (_) =>
                WeatherCubit(LocationService(), WeatherService())..loadNearby(),
          ),
          BlocProvider(create: (_) => MatchingCubit(MatchingService())),
          BlocProvider(
            create: (_) => GdacsCubit(GdacsService())..loadLocalAlerts(),
          ),
          BlocProvider(
            create: (_) => AnnouncementCubit(
              AnnouncementService(),
              deviceToken: () => FirebaseMessagingService().fcmToken,
              pushes: FirebaseMessagingService().arrivals,
            )..loadAnnouncements(),
          ),
          BlocProvider(
            create: (_) => IncidentFeedCubit(IncidentService(), GdacsService()),
          ),
          // Sends hazard reports saved while offline, once back online.
          BlocProvider(
            lazy: false,
            create: (_) =>
                PendingReportsCubit(IncidentService(), MediaUploadService())
                  ..refresh(),
          ),
          BlocProvider(
            create: (ctx) => IncidentReporterCubit(
              IncidentService(),
              MediaUploadService(),
              preferences,
              () => ctx.read<PendingReportsCubit>().refresh(),
            ),
          ),
          BlocProvider(
            create: (_) => MyReportsCubit(
              IncidentService(),
              FlutterLocalNotificationsPlugin(),
            ),
          ),
          BlocProvider(create: (_) => InsightCubit(InsightService())),
          BlocProvider(create: (_) => PredictionsCubit(PredictionService())),
          BlocProvider(
            create: (_) => MapDataCubit(IncidentService(), MapOverlayService()),
          ),
        ],
        child: BlocListener<PendingReportsCubit, PendingReportsState>(
          listenWhen: (a, b) => a.eventId != b.eventId,
          listener: (context, s) {
            final sent = s.sent;
            if (sent != null) {
              context.read<MyReportsCubit>().addReport(sent);
            }
            final notice = s.notice;
            if (notice != null) {
              _messengerKey.currentState?.showSnackBar(
                SnackBar(content: Text(notice)),
              );
            }
          },
          child: BlocBuilder<ThemeCubit, ThemeMode>(
            builder: (context, themeMode) => MaterialApp.router(
              title: 'Vanguard',
              debugShowCheckedModeBanner: false,
              scaffoldMessengerKey: _messengerKey,
              theme: lightMode,
              darkTheme: darkMode,
              themeMode: themeMode,
              routerConfig: router,
            ),
          ),
        ),
      ),
    );
  }
}

/// Root messenger
final _messengerKey = GlobalKey<ScaffoldMessengerState>();
