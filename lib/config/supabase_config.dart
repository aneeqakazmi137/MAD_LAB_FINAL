/// Supabase project settings.
///
/// Put your Project URL and anon public key from
/// Supabase Dashboard > Project Settings > API here.
///
/// When both values are empty, the app runs in offline-only mode.
class SupabaseConfig {
  static const String url = 'https://YOUR-PROJECT.supabase.co';
  static const String anonKey = 'YOUR-ANON-PUBLIC-KEY';

  static bool get isConfigured =>
      url.isNotEmpty &&
      anonKey.isNotEmpty &&
      !url.contains('YOUR-PROJECT') &&
      !anonKey.contains('YOUR-ANON');
}
