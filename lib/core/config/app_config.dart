import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:vanguard_mobile/core/config/app_data_mode.dart';

/// Available runtime application environments.
enum AppEnvironment { development, staging, production, physical }


class AppConfig {
  AppConfig._();

  static AppEnvironment _environment = AppEnvironment.development;

  /// The active application environment.
  static AppEnvironment get environment => _environment;

  static AppDataMode get dataMode =>
      const bool.fromEnvironment('INTEGRATION_TEST')
      ? AppDataMode.api
      : parseAppDataMode(dotenv.env['APP_DATA_MODE']);

  /// Initializes the environment configuration at app startup.
  static Future<void> initialize() async {
    const envArg = String.fromEnvironment('ENV', defaultValue: '');

    // 1. Resolve environment flavor
    switch (envArg.trim().toLowerCase()) {
      case 'production':
      case 'prod':
        _environment = AppEnvironment.production;
        break;
      case 'staging':
      case 'stage':
        _environment = AppEnvironment.staging;
        break;
      case 'physical':
      case 'device':
        _environment = AppEnvironment.physical;
        break;
      case 'development':
      case 'dev':
      default:
        _environment = AppEnvironment.development;
        break;
    }

    // 2. Load target dotenv file, falling back gracefully
    final targetEnvFile = envArg.isNotEmpty
        ? 'assets/config/.env.public.${_environment.name}'
        : 'assets/config/.env.public';
    try {
      await dotenv.load(fileName: targetEnvFile);
      if (kDebugMode) {
        debugPrint(
          '[AppConfig] Successfully loaded environment: $targetEnvFile',
        );
      }
    } catch (_) {
      try {
        await dotenv.load(fileName: 'assets/config/.env.public');
        if (kDebugMode) {
          debugPrint('[AppConfig] Loaded fallback .env file');
        }
      } catch (e) {
        if (kDebugMode) {
          debugPrint(
            '[AppConfig] Warning: No .env file loaded ($e). Using defaults.',
          );
        }
      }
    }

    if (kDebugMode) {
      debugPrint(
        '[AppConfig] Active Environment: ${_environment.name.toUpperCase()}',
      );
      debugPrint('[AppConfig] Base API URL: $apiBaseUrl');
    }
  }

  /// Dynamic Base URL for the Vanguard FastAPI backend (`/api/v1`).
  ///
  /// Priority:
  /// 1. Compile-time `--dart-define=API_BASE_URL=...` (Highest priority)
  /// 2. Loaded `.env` / `.env.<env>` `API_BASE_URL` or `FLUTTER_API_BASE_URL`
  /// 3. Environment-specific defaults
  static String get apiBaseUrl {
    const dartDefineUrl = String.fromEnvironment(
      'API_BASE_URL',
      defaultValue: '',
    );
    if (dartDefineUrl.trim().isNotEmpty) {
      return _normalize(dartDefineUrl);
    }

    final envUrl =
        dotenv.env['API_BASE_URL'] ?? dotenv.env['FLUTTER_API_BASE_URL'];
    if (envUrl != null && envUrl.trim().isNotEmpty) {
      final trimmed = envUrl.trim();

      if (_environment == AppEnvironment.physical) {
        final hostIp = dotenv.env['HOST_IP'] ?? dotenv.env['LOCAL_IP'];
        if (hostIp != null && hostIp.isNotEmpty) {
          return _normalize(
            trimmed
                .replaceAll('10.0.2.2', hostIp)
                .replaceAll('localhost', hostIp)
                .replaceAll('127.0.0.1', hostIp),
          );
        }
      }

      return _normalize(trimmed);
    }

    switch (_environment) {
      case AppEnvironment.production:
        return 'https://api.vanguard.gov.my/api/v1';
      case AppEnvironment.staging:
        return 'https://staging-api.vanguard.gov.my/api/v1';
      case AppEnvironment.physical:
        final hostIp = dotenv.env['HOST_IP'] ?? '192.168.1.100';
        return 'http://$hostIp:8000/api/v1';
      case AppEnvironment.development:
        if (kIsWeb) return 'http://localhost:8000/api/v1';
        if (!kIsWeb && Platform.isAndroid) return 'http://10.0.2.2:8000/api/v1';
        return 'http://localhost:8000/api/v1';
    }
  }

  static String _normalize(String url) {
    var u = url.trim();
    if (u.endsWith('/')) {
      u = u.substring(0, u.length - 1);
    }
    return u;
  }

  // ─── Supabase Configuration ───────────────────────────────────────────────

  static String get supabaseUrl =>
      const String.fromEnvironment(
        'FLUTTER_SUPABASE_PROJECT_URL',
        defaultValue: '',
      ).ifEmpty(
        dotenv.env['FLUTTER_SUPABASE_PROJECT_URL'] ??
            dotenv.env['SUPABASE_URL'] ??
            '',
      );

  static String get supabaseAnonKey =>
      const String.fromEnvironment(
        'FLUTTER_SUPABASE_PUBLISHABLE_KEY',
        defaultValue: '',
      ).ifEmpty(
        dotenv.env['FLUTTER_SUPABASE_PUBLISHABLE_KEY'] ??
            dotenv.env['SUPABASE_KEY'] ??
            '',
      );

  // ─── Third Party Services ──────────────────────────────────────────────────

  static String get agoraAppId => const String.fromEnvironment(
    'FLUTTER_AGORA_APP_ID',
    defaultValue: '',
  ).ifEmpty(dotenv.env['FLUTTER_AGORA_APP_ID'] ?? '');

  static String get aiUid => dotenv.env['FLUTTER_AI_UID'] ?? 'XXXX';

  static String get porcupineAccessKey =>
      dotenv.env['FLUTTER_PORCUPINE_ACCESS_KEY'] ?? '';

  // ─── Flags ─────────────────────────────────────────────────────────────────

  static bool get isProduction => _environment == AppEnvironment.production;
  static bool get isStaging => _environment == AppEnvironment.staging;
  static bool get isDevelopment => _environment == AppEnvironment.development;
  static bool get isPhysical => _environment == AppEnvironment.physical;
}

extension on String {
  String ifEmpty(String fallback) => trim().isEmpty ? fallback : this;
}
