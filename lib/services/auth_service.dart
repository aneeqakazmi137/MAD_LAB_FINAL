import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../db/app_database.dart';
import 'sync_service.dart';

/// Handles registration, login, logout and the saved session.
///
/// Login works offline with the local SQLite database.
/// When Supabase is configured, the same email and password are also used
/// for Supabase Auth, so online data can be synced.
class AuthService {
  AuthService._();
  static final AuthService instance = AuthService._();

  static const String _sessionKey = 'logged_in_user_uuid';

  Map<String, dynamic>? currentUser;

  static String hashPassword(String password) => sha256.convert(utf8.encode(password)).toString();

  static String? validateEmail(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return 'Email is required';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)) return 'Enter a valid email';
    return null;
  }

  static String? validateLogin(String? value) {
    final v = (value ?? '').trim();
    if (v.isEmpty) return 'Login is required';
    if (v.length < 3) return 'Login must be at least 3 characters';
    return null;
  }

  static String? validatePassword(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Password is required';
    if (v.length < 6) return 'Password must be at least 6 characters';
    return null;
  }

  /// Restores the saved session from shared preferences.
  Future<bool> restoreSession() async {
    final prefs = await SharedPreferences.getInstance();
    final uuid = prefs.getString(_sessionKey);
    if (uuid == null) return false;
    final db = await AppDatabase.instance.db;
    final rows = await db.query('arf_user', where: 'uuid = ? AND deleted = 0', whereArgs: [uuid], limit: 1);
    if (rows.isEmpty) return false;
    currentUser = rows.first;
    return true;
  }

  /// Creates a new user. Tries Supabase sign up when online. If the internet
  /// is not available, the user is still created locally and synced later.
  Future<String?> register({
    required String firstName,
    required String lastName,
    required String login,
    required String email,
    required String password,
    int? langId,
    String? gender,
  }) async {
    final db = await AppDatabase.instance.db;
    final normalizedLogin = login.trim().toLowerCase();
    final cleanEmail = email.trim().toLowerCase();

    final existing = await db.query(
      'arf_user',
      where: 'login = ? OR email = ?',
      whereArgs: [normalizedLogin, cleanEmail],
      limit: 1,
    );
    if (existing.isNotEmpty) {
      return 'This login or email is already registered';
    }

    final hash = hashPassword(password);
    final values = <String, dynamic>{
      'login': normalizedLogin,
      'first_name': firstName.trim(),
      'last_name': lastName.trim(),
      'email': cleanEmail,
      'password_hash': hash,
      'lang_id': langId,
    };

    final onlineId = await SyncService.instance.signUpOnline(
      email: cleanEmail,
      password: password,
      login: normalizedLogin,
      firstName: firstName.trim(),
      lastName: lastName.trim(),
    );

    final int id;
    if (onlineId != null) {
      values['uuid'] = onlineId;
      id = await AppDatabase.instance.insertRow('arf_user', values, dirty: false);
    } else {
      id = await AppDatabase.instance.insertRow('arf_user', values, dirty: true);
    }
    final user = await AppDatabase.instance.findById('arf_user', 'user_id', id);
    if (user != null) {
      await _saveSession(user);
    }
    return null;
  }

  /// Logs the user in. It first checks the local database (offline login).
  /// If the user is not on this device and Supabase is reachable, it tries
  /// the Supabase login and saves the user locally for later offline use.
  Future<String?> login(String loginOrEmail, String password) async {
    final db = await AppDatabase.instance.db;
    final key = loginOrEmail.trim().toLowerCase();
    final hash = hashPassword(password);
    final rows = await db.query(
      'arf_user',
      where: '(login = ? OR email = ?) AND deleted = 0',
      whereArgs: [key, key],
      limit: 1,
    );
    if (rows.isNotEmpty) {
      if (rows.first['password_hash'] != hash) {
        return 'Wrong password';
      }
      await _saveSession(rows.first);
      // Make sure we also have an online session for sync.
      final email = rows.first['email'] as String?;
      if (email != null && SyncService.instance.isConfigured && !SyncService.instance.hasOnlineSession) {
        await SyncService.instance.signInOnline(email, password);
      }
      return null;
    }

    // Not found locally. Try online login with email.
    final onlineId = await SyncService.instance.signInOnline(key, password);
    if (onlineId == null) {
      return 'User not found. Check your login/email or register first.';
    }
    final values = <String, dynamic>{
      'uuid': onlineId,
      'login': key.split('@').first,
      'email': key,
      'password_hash': hash,
      'dirty': 0,
    };
    final id = await AppDatabase.instance.insertRow('arf_user', values, dirty: false);
    final user = await AppDatabase.instance.findById('arf_user', 'user_id', id);
    if (user == null) return 'Login failed while saving user';
    await _saveSession(user);
    return null;
  }

  Future<void> _saveSession(Map<String, dynamic> user) async {
    currentUser = user;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sessionKey, user['uuid'] as String);
  }

  Future<void> logout() async {
    currentUser = null;
    await SyncService.instance.signOutOnline();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_sessionKey);
  }
}
