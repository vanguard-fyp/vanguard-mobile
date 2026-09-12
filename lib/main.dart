import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:vanguard_mobile/data/service/firebase_messaging_service.dart';
import 'package:vanguard_mobile/data/service/supabase_api_service.dart';
import 'package:vanguard_mobile/core/config/app_data_mode.dart';
import 'package:vanguard_mobile/core/router.dart';
import 'package:vanguard_mobile/core/theme/theme.dart';
import 'package:vanguard_mobile/domain/home_page/home_cubit.dart';
import 'package:vanguard_mobile/domain/auth/auth_cubit.dart';
import 'package:vanguard_mobile/domain/emergency_contact/emergency_contacts_cubit.dart';
import 'package:vanguard_mobile/data/mock/mock_emergency_contact_service.dart';
import 'package:vanguard_mobile/data/service/location_service.dart';
import 'package:vanguard_mobile/domain/location/location_cubit.dart';
import 'package:vanguard_mobile/domain/weather/weather_cubit.dart';
import 'package:vanguard_mobile/domain/sentiment/sentiment_provider.dart';
import 'package:vanguard_mobile/data/service/weather_service.dart';
import 'package:vanguard_mobile/domain/theme/theme_cubit.dart';
import 'package:vanguard_mobile/domain/agora/agora_provider.dart';
import 'package:vanguard_mobile/data/service/agora_service.dart';
import 'package:vanguard_mobile/domain/ai_voice/ai_voice_assistant_provider.dart';
import 'package:vanguard_mobile/domain/matching/matching_cubit.dart';
import 'package:vanguard_mobile/domain/disaster/gdacs_cubit.dart';
import 'package:vanguard_mobile/data/service/gdacs_service.dart';
import 'package:vanguard_mobile/data/service/matching_service.dart';
import 'package:vanguard_mobile/data/mock/mock_matching_service.dart';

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
    } catch (e) {
    }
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
        BlocProvider(create: (_) => VoiceCallCubit(AgoraService())),
        BlocProvider(create: (_) => AIAssistantCubit()),
        BlocProvider(create: (_) => SentimentFeedCubit()),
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
