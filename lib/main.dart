import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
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
import 'package:vanguard_mobile/data/mock/mock_emergency_contact_service.dart';
import 'package:vanguard_mobile/data/mock/mock_nearby_contact_service.dart';
import 'package:vanguard_mobile/data/service/emergency_contact/nearby_contact_service.dart';
import 'package:vanguard_mobile/data/service/location/location_service.dart';
import 'package:vanguard_mobile/domain/location/location_cubit.dart';
import 'package:vanguard_mobile/domain/weather/weather_cubit.dart';
import 'package:vanguard_mobile/data/service/weather/weather_service.dart';
import 'package:vanguard_mobile/domain/theme/theme_cubit.dart';
import 'package:vanguard_mobile/domain/agora/agora_provider.dart';
import 'package:vanguard_mobile/data/service/matching/agora_service.dart';
import 'package:vanguard_mobile/domain/ai_voice/ai_voice_assistant_provider.dart';
import 'package:vanguard_mobile/domain/matching/matching_cubit.dart';
import 'package:vanguard_mobile/domain/disaster/gdacs_cubit.dart';
import 'package:vanguard_mobile/data/service/incidents/gdacs_service.dart';
import 'package:vanguard_mobile/data/service/matching/matching_service.dart';
import 'package:vanguard_mobile/data/mock/mock_matching_service.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:vanguard_mobile/data/service/announcement/announcement_service.dart';
import 'package:vanguard_mobile/data/mock/mock_announcement_service.dart';
import 'package:vanguard_mobile/data/service/incidents/incident_service.dart';
import 'package:vanguard_mobile/data/service/notification/media_upload_service.dart';
import 'package:vanguard_mobile/data/service/map/map_poi_service.dart';
import 'package:vanguard_mobile/data/service/map/map_overlay_service.dart';
import 'package:vanguard_mobile/data/mock/mock_map_overlay_service.dart';
import 'package:vanguard_mobile/domain/map/map_data_cubit.dart';
import 'package:vanguard_mobile/domain/announcement/announcement_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/incident_feed_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/incident_reporter_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/insight_cubit.dart';
import 'package:vanguard_mobile/domain/incidents/my_reports_cubit.dart';
import 'package:vanguard_mobile/data/service/incidents/insight_service.dart';
import 'package:vanguard_mobile/data/mock/mock_insight_service.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await dotenv.load(fileName: '.env');

  final prefs = await SharedPreferences.getInstance();
  final dataMode = parseAppDataMode(dotenv.env['APP_DATA_MODE']);

  // The default mock mode makes the inherited mobile app runnable while the
  // Vanguard API gains the mobile-specific endpoints it still lacks.
  if (dataMode == AppDataMode.api) {
    await SupabaseApiService().initializeSupabase();
  }

  // Initialize Firebase AFTER Supabase
  if (dataMode == AppDataMode.api) {
    try {
      await Firebase.initializeApp();

      // Set up background message handler
      FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

      // Initialize Firebase Messaging (this will now save token to Supabase)
      await FirebaseMessagingService().initialize();
    } catch (e) {}
  }

  final authCubit = AuthCubit(dataMode);
  runApp(
    MyApp(
      preferences: prefs,
      dataMode: dataMode,
      authCubit: authCubit,
      router: createRouter(authCubit),
    ),
  );
}

class MyApp extends StatelessWidget {
  const MyApp({
    super.key,
    required this.preferences,
    required this.dataMode,
    required this.authCubit,
    required this.router,
  });

  final SharedPreferences preferences;
  final AppDataMode dataMode;
  final AuthCubit authCubit;
  final GoRouter router;

  // This widget is the root of your application.
  @override
  Widget build(BuildContext context) {
    return MultiBlocProvider(
      providers: [
        BlocProvider(create: (_) => ThemeCubit(preferences)),
        BlocProvider(create: (_) => HomeCubit()),
        BlocProvider.value(value: authCubit),
        BlocProvider(
          create: (_) =>
              EmergencyContactsCubit(MockEmergencyContactService())
                ..loadContacts(),
        ),
        BlocProvider(
          create: (_) => NearbyContactsCubit(
            dataMode == AppDataMode.mock
                ? MockNearbyContactService()
                : NearbyContactService(),
          )..loadNearby(),
        ),
        BlocProvider(create: (_) => VoiceCallCubit(AgoraService())),
        BlocProvider(create: (_) => AIAssistantCubit()),
        BlocProvider(create: (_) => LocationCubit(LocationService())..load()),
        BlocProvider(
          create: (_) =>
              WeatherCubit(LocationService(), WeatherService())..loadNearby(),
        ),
        BlocProvider(
          create: (_) => MatchingCubit(
            dataMode == AppDataMode.mock
                ? MockMatchingService()
                : MatchingService(),
          ),
        ),
        BlocProvider(
          create: (_) => GdacsCubit(GdacsService())..loadLocalAlerts(),
        ),
        BlocProvider(
          create: (_) => AnnouncementCubit(
            dataMode == AppDataMode.mock
                ? MockAnnouncementService()
                : AnnouncementService(),
          )..loadAnnouncements(),
        ),
        BlocProvider(
          create: (_) => IncidentFeedCubit(IncidentService(), GdacsService()),
        ),
        BlocProvider(
          create: (_) => IncidentReporterCubit(
            IncidentService(),
            MediaUploadService(),
            preferences,
          ),
        ),
        BlocProvider(
          create: (_) => MyReportsCubit(
            IncidentService(),
            FlutterLocalNotificationsPlugin(),
          ),
        ),
        BlocProvider(
          create: (_) => InsightCubit(
            dataMode == AppDataMode.mock
                ? MockInsightService()
                : InsightService(),
          ),
        ),
        BlocProvider(
          create: (_) => MapDataCubit(
            MapPoiService(),
            IncidentService(),
            dataMode == AppDataMode.mock
                ? MockMapOverlayService()
                : MapOverlayService(),
          ),
        ),
      ],
      child: BlocBuilder<ThemeCubit, ThemeMode>(
        builder: (context, themeMode) => MaterialApp.router(
          title: 'Vanguard',
          debugShowCheckedModeBanner: false,
          theme: lightMode,
          darkTheme: darkMode,
          themeMode: themeMode,
          routerConfig: router,
        ),
      ),
    );
  }
}
