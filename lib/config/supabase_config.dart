/// Supabase project settings.
///
/// Project URL and publishable (anon public) key from
/// Supabase Dashboard > Project Settings > API Keys.
///
/// When both values are empty, the app runs in offline-only mode.
class SupabaseConfig {
  static const String url = 'https://botlsfhbpulgwicjwxda.supabase.co';
  static const String publishableKey = 'sb_publishable_rO3UV0ZoCV1dd7WLZbKO8w_Phf0t9X5';

  static bool get isConfigured =>
      url.isNotEmpty &&
      publishableKey.isNotEmpty &&
      !url.contains('YOUR-PROJECT') &&
      !publishableKey.contains('YOUR-');
}
