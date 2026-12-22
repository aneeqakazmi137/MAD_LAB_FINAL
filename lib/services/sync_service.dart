import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../db/app_database.dart';

/// Connects the app to Supabase for online login and data sync.
///
/// Local SQLite is always the main database. Every sync table has a `uuid`
/// and a `dirty` column. Sync sends dirty rows to the Supabase table
/// `arf_records` and pulls rows that changed on the server after the last sync.
///
/// Required Supabase SQL (run once in the Supabase SQL editor):
///
///   create table if not exists public.arf_records (
///     id text primary key,
///     user_id uuid not null references auth.users(id) on delete cascade
///       default auth.uid(),
///     table_name text not null,
///     data jsonb not null,
///     updated_at timestamptz not null default now()
///   );
///   alter table public.arf_records enable row level security;
///   create policy "own rows select" on public.arf_records
///     for select using (user_id = auth.uid());
///   create policy "own rows insert" on public.arf_records
///     for insert with check (user_id = auth.uid());
///   create policy "own rows update" on public.arf_records
///     for update using (user_id = auth.uid());
///   grant select, insert, update, delete on public.arf_records to authenticated;
class SyncService {
  SyncService._();
  static final SyncService instance = SyncService._();

  static const String _lastSyncKey = 'last_sync_time';

  bool get isConfigured => SupabaseConfig.isConfigured;

  SupabaseClient? get _client {
    if (!SupabaseConfig.isConfigured) return null;
    try {
      return Supabase.instance.client;
    } catch (_) {
      return null;
    }
  }

  Future<String?> lastSyncTime() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_lastSyncKey);
  }

  /// True when Supabase is configured and the user has an online session.
  bool get hasOnlineSession => _client?.auth.currentSession != null;

  /// Checks if the Supabase server can be reached.
  Future<bool> isServerOnline() async {
    final client = _client;
    if (client == null) return false;
    try {
      await client.from('arf_records').select('id').limit(1).timeout(const Duration(seconds: 4));
      return true;
    } catch (_) {
      return false;
    }
  }

  /// Signs up with Supabase Auth. Returns the auth user id, or null on failure.
  Future<String?> signUpOnline({
    required String email,
    required String password,
    required String login,
    required String firstName,
    required String lastName,
  }) async {
    final client = _client;
    if (client == null) return null;
    try {
      final res = await client.auth.signUp(
        email: email,
        password: password,
        data: {'login': login, 'first_name': firstName, 'last_name': lastName},
      );
      return res.user?.id;
    } catch (_) {
      return null;
    }
  }

  /// Signs in with Supabase Auth using email and password.
  /// Returns the auth user id, or null on failure.
  Future<String?> signInOnline(String email, String password) async {
    final client = _client;
    if (client == null) return null;
    try {
      final res = await client.auth.signInWithPassword(email: email, password: password);
      return res.user?.id;
    } catch (_) {
      return null;
    }
  }

  Future<void> signOutOnline() async {
    try {
      await _client?.auth.signOut();
    } catch (_) {
      // Offline, ignore.
    }
  }

  /// Pushes dirty local rows and pulls server changes. Returns a status message.
  Future<String> syncAll() async {
    if (!SupabaseConfig.isConfigured) {
      return 'Online sync is not configured. Add Supabase URL and key in lib/config/supabase_config.dart.';
    }
    final client = _client!;
    if (client.auth.currentSession == null) {
      return 'You are not signed in online. Log out and log in again with the internet on.';
    }

    final appDb = AppDatabase.instance;
    final db = await appDb.db;

    try {
      // 1. Push local dirty rows.
      final rowsToPush = <Map<String, dynamic>>[];
      final now = DateTime.now().toUtc().toIso8601String();
      for (final table in AppDatabase.syncTables) {
        final rows = await db.query(table, where: 'dirty = 1');
        for (final row in rows) {
          rowsToPush.add({
            'id': '$table:${row['uuid']}',
            'table_name': table,
            'data': row,
            'updated_at': now,
          });
        }
      }
      if (rowsToPush.isNotEmpty) {
        await client.from('arf_records').upsert(rowsToPush, onConflict: 'id').timeout(const Duration(seconds: 10));
      }
      for (final table in AppDatabase.syncTables) {
        await db.update(table, {'dirty': 0}, where: 'dirty = 1');
      }

      // 2. Pull changes from the server made after the last sync.
      final prefs = await SharedPreferences.getInstance();
      final since = prefs.getString(_lastSyncKey) ?? '1970-01-01T00:00:00.000Z';
      final remote = await client
          .from('arf_records')
          .select('table_name, data, updated_at')
          .gt('updated_at', since)
          .order('updated_at')
          .timeout(const Duration(seconds: 10));

      var pulled = 0;
      for (final item in (remote as List)) {
        final map = item as Map<String, dynamic>;
        final table = map['table_name'] as String?;
        final data = map['data'] as Map<String, dynamic>?;
        if (table == null || data == null) continue;
        final uuid = data['uuid'] as String?;
        if (uuid == null || !AppDatabase.syncTables.contains(table)) continue;
        final existing = await db.query(table, where: 'uuid = ?', whereArgs: [uuid], limit: 1);
        if (existing.isEmpty) {
          final clean = Map<String, dynamic>.from(data);
          clean['dirty'] = 0;
          try {
            await db.insert(table, clean);
            pulled++;
          } catch (_) {
            // Related row is missing locally, skip it.
          }
        }
      }

      await prefs.setString(_lastSyncKey, now);
      return 'Sync done. Sent ${rowsToPush.length}, received $pulled records.';
    } catch (e) {
      return 'Sync failed (offline?). Data is saved locally and will sync later.';
    }
  }
}
