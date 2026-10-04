import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:vanguard_mobile/core/config/app_config.dart';

/// Bootstraps the global Supabase client used across the app.
class SupabaseApiService {
  SupabaseApiService();

  String get baseURL => AppConfig.supabaseUrl;

  String get publishableKey => AppConfig.supabaseAnonKey;

  /// True when both a URL and key are present, so Supabase can be initialized.
  bool get isConfigured => baseURL.isNotEmpty && publishableKey.isNotEmpty;

  Future<void> initializeSupabase() async {
    if (!isConfigured) return;
    await Supabase.initialize(
      url: baseURL,
      publishableKey: publishableKey,
      debug: false, // Disable logging
    );
  }
}
