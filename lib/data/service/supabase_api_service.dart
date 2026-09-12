import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SupabaseApiService {
  final String baseURL = dotenv.env['FLUTTER_SUPABASE_PROJECT_URL'] ?? '';
  final String anonKey = dotenv.env['FLUTTER_SUPABASE_ANON_KEY'] ?? '';

  SupabaseApiService();

  Future<void> initializeSupabase() async {
    await Supabase.initialize(
      url: baseURL,
      publishableKey: anonKey,
      debug: false, // Disable logging
    );
  }
}
