import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Supabase connection settings, supplied at build/run time:
///
///   flutter run --dart-define-from-file=supabase.json
///
/// where `supabase.json` (git-ignored) contains:
///   { "SUPABASE_URL": "https://xxxx.supabase.co", "SUPABASE_ANON_KEY": "..." }
///
/// SUPABASE_ANON_KEY takes the project's public key: either the
/// "publishable" key (sb_publishable_...) or the legacy "anon" key (eyJ...).
/// Never put the secret / service_role key in the apps.
class SupabaseConfig {
  SupabaseConfig._();

  static const String url = String.fromEnvironment('SUPABASE_URL');
  static const String anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  static bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;

  static bool _initialized = false;

  /// True once Supabase has been initialized and can be used.
  static bool get isReady => _initialized;

  /// Initialize Supabase if credentials were provided. Never throws: without
  /// credentials (or if init fails) the apps keep working offline.
  static Future<void> initialize() async {
    if (!isConfigured || _initialized) return;
    try {
      await Supabase.initialize(url: url, publishableKey: anonKey);
      _initialized = true;
    } catch (e) {
      debugPrint('Supabase initialization failed: $e');
    }
  }

  static SupabaseClient get client => Supabase.instance.client;
}
