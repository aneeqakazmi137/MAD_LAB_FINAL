import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// Local SQLite database built from the ERD (ARF schema).
class AppDatabase {
  AppDatabase._();
  static final AppDatabase instance = AppDatabase._();

  static const String dbName = 'arf_lab.db';

  /// Tables that take part in online sync.
  static const List<String> syncTables = [
    'arf_user',
    'arf_org',
    'arf_site',
    'arf_demographic',
    'arf_stimulus',
    'arf_stimgrp',
    'arf_registration',
    'arf_site_visit',
  ];

  Database? _db;

  static Future<void> initFactory() async {
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    }
  }

  Future<Database> get db async {
    _db ??= await _open();
    return _db!;
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }

  Future<Database> _open({String? path}) async {
    String dbPath;
    if (path != null) {
      dbPath = path;
    } else {
      final dir = await getApplicationSupportDirectory();
      if (!await dir.exists()) {
        await dir.create(recursive: true);
      }
      dbPath = p.join(dir.path, dbName);
    }
    return databaseFactory.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) async {
          await db.execute('PRAGMA foreign_keys = ON');
        },
        onCreate: (db, version) async {
          await _createSchema(db);
          await _seedLookups(db);
        },
      ),
    );
  }

  /// Opens a database at a custom path. Used by tests.
  Future<void> openAt(String path) async {
    await _db?.close();
    _db = await _open(path: path);
  }

  static String newUuid() {
    final rnd = Random.secure();
    final now = DateTime.now().microsecondsSinceEpoch.toRadixString(16);
    final r1 = List.generate(16, (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    return '$now-$r1';
  }

  static String nowIso() => DateTime.now().toIso8601String();

  /// Shows an ISO timestamp in a short local format: YYYY-MM-DD HH:MM.
  static String formatTs(dynamic value) {
    if (value == null) return '-';
    final dt = DateTime.tryParse(value.toString())?.toLocal();
    if (dt == null) return value.toString();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${dt.year}-${two(dt.month)}-${two(dt.day)} ${two(dt.hour)}:${two(dt.minute)}';
  }

  Future<void> _createSchema(Database db) async {
    final batch = db.batch();

    batch.execute('''
      CREATE TABLE arf_lang (
        lang_id INTEGER PRIMARY KEY AUTOINCREMENT,
        lang_name TEXT NOT NULL,
        lang_name_en TEXT,
        lang_alpha2 TEXT,
        lang_alpha3 TEXT
      )''');

    batch.execute('''
      CREATE TABLE arf_gender (
        gender_id INTEGER PRIMARY KEY AUTOINCREMENT,
        gender_name TEXT NOT NULL,
        gender_name_en TEXT
      )''');

    batch.execute('''
      CREATE TABLE arf_marital_status (
        marital_status_id INTEGER PRIMARY KEY AUTOINCREMENT,
        marital_status_name TEXT NOT NULL,
        marital_status_name_en TEXT
      )''');

    batch.execute('''
      CREATE TABLE arf_age_group (
        age_group_id INTEGER PRIMARY KEY AUTOINCREMENT,
        age_group_name TEXT NOT NULL,
        age_group_name_en TEXT,
        age_min INTEGER,
        age_max INTEGER
      )''');

    batch.execute('''
      CREATE TABLE arf_geo_country (
        country_id INTEGER PRIMARY KEY AUTOINCREMENT,
        country_name TEXT NOT NULL,
        country_name_en TEXT,
        iso3166_1_alpha2 TEXT,
        iso3166_1_alpha3 TEXT,
        iso3166_1_num3 TEXT,
        fips10_4_code TEXT
      )''');

    batch.execute('''
      CREATE TABLE arf_geo_region (
        region_id INTEGER PRIMARY KEY AUTOINCREMENT,
        country_id INTEGER REFERENCES arf_geo_country(country_id),
        region_name TEXT NOT NULL,
        region_name_en TEXT,
        iso3166_2_code TEXT,
        fips10_4_code TEXT
      )''');

    batch.execute('''
      CREATE TABLE arf_org (
        org_id INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid TEXT UNIQUE,
        org_name TEXT NOT NULL,
        org_name_en TEXT,
        phone TEXT,
        fax TEXT,
        address TEXT,
        record_last_update TEXT,
        record_start_date TEXT,
        record_end_date TEXT,
        deleted INTEGER DEFAULT 0,
        dirty INTEGER DEFAULT 1
      )''');

    batch.execute('''
      CREATE TABLE arf_user (
        user_id INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid TEXT UNIQUE,
        nurse_id TEXT,
        login TEXT NOT NULL UNIQUE,
        first_name TEXT,
        middle_name TEXT,
        last_name TEXT,
        email TEXT,
        date_of_birth TEXT,
        lang_id INTEGER REFERENCES arf_lang(lang_id),
        gender_id INTEGER REFERENCES arf_gender(gender_id),
        marital_status_id INTEGER REFERENCES arf_marital_status(marital_status_id),
        home_region_id INTEGER REFERENCES arf_geo_region(region_id),
        organization_id INTEGER REFERENCES arf_org(org_id),
        password_hash TEXT NOT NULL,
        record_last_update TEXT,
        record_start_date TEXT,
        record_end_date TEXT,
        deleted INTEGER DEFAULT 0,
        dirty INTEGER DEFAULT 1
      )''');

    batch.execute('''
      CREATE TABLE arf_site (
        site_id INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid TEXT UNIQUE,
        name TEXT NOT NULL,
        name_en TEXT,
        description TEXT,
        description_en TEXT,
        home_page TEXT,
        launch_date TEXT,
        close_date TEXT,
        enabled INTEGER DEFAULT 1,
        currency_name TEXT,
        currency_alpha3 TEXT,
        language_name TEXT,
        language_alpha2 TEXT,
        language_alpha3 TEXT,
        default_catalog_name TEXT,
        record_last_update TEXT,
        record_start_date TEXT,
        record_end_date TEXT,
        deleted INTEGER DEFAULT 0,
        dirty INTEGER DEFAULT 1
      )''');

    batch.execute('''
      CREATE TABLE arf_demographic (
        demographic_id INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid TEXT UNIQUE,
        gender_id INTEGER REFERENCES arf_gender(gender_id),
        age_group_id INTEGER REFERENCES arf_age_group(age_group_id),
        marital_status_id INTEGER REFERENCES arf_marital_status(marital_status_id),
        region_id INTEGER REFERENCES arf_geo_region(region_id),
        record_last_update TEXT,
        record_start_date TEXT,
        deleted INTEGER DEFAULT 0,
        dirty INTEGER DEFAULT 1
      )''');

    batch.execute('''
      CREATE TABLE arf_stimulus (
        stimulus_id INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid TEXT UNIQUE,
        stimulus_name TEXT NOT NULL,
        stimulus_desc TEXT,
        stimulus_type TEXT,
        most_recent TEXT,
        record_last_update TEXT,
        record_start_date TEXT,
        record_end_date TEXT,
        deleted INTEGER DEFAULT 0,
        dirty INTEGER DEFAULT 1
      )''');

    batch.execute('''
      CREATE TABLE arf_stimgrp (
        stimgrp_id INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid TEXT UNIQUE,
        name TEXT NOT NULL,
        hash_value TEXT,
        length INTEGER,
        record_start_date TEXT,
        record_last_update TEXT,
        deleted INTEGER DEFAULT 0,
        dirty INTEGER DEFAULT 1
      )''');

    batch.execute('''
      CREATE TABLE arf_stimgrp_mbs (
        stimgrp_id INTEGER NOT NULL REFERENCES arf_stimgrp(stimgrp_id) ON DELETE CASCADE,
        stimulus_id INTEGER NOT NULL REFERENCES arf_stimulus(stimulus_id) ON DELETE CASCADE,
        PRIMARY KEY (stimgrp_id, stimulus_id)
      )''');

    batch.execute('''
      CREATE TABLE arf_registration (
        registration_id INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid TEXT UNIQUE,
        registration_timestamp TEXT,
        registration_day_id INTEGER,
        registration_time_id INTEGER,
        registrant_id INTEGER REFERENCES arf_user(user_id),
        stimgrp_id INTEGER REFERENCES arf_stimgrp(stimgrp_id),
        registrar_id INTEGER REFERENCES arf_user(user_id),
        demographic_id INTEGER REFERENCES arf_demographic(demographic_id),
        site_id INTEGER REFERENCES arf_site(site_id),
        site_visit_id INTEGER REFERENCES arf_site_visit(site_visit_id),
        session_id TEXT,
        record_start_date TEXT,
        record_last_update TEXT,
        deleted INTEGER DEFAULT 0,
        dirty INTEGER DEFAULT 1
      )''');

    batch.execute('''
      CREATE TABLE arf_site_visit (
        site_visit_id INTEGER PRIMARY KEY AUTOINCREMENT,
        uuid TEXT UNIQUE,
        start_timestamp TEXT,
        start_day_id INTEGER,
        start_time_id INTEGER,
        end_day_id INTEGER,
        end_time_id INTEGER,
        start_visit_timestamp TEXT,
        visitor_id INTEGER REFERENCES arf_user(user_id),
        stimgrp_id INTEGER REFERENCES arf_stimgrp(stimgrp_id),
        demographic_id INTEGER REFERENCES arf_demographic(demographic_id),
        site_id INTEGER REFERENCES arf_site(site_id),
        entry_site_id INTEGER REFERENCES arf_site(site_id),
        exit_site_id INTEGER REFERENCES arf_site(site_id),
        referring_site_id INTEGER REFERENCES arf_site(site_id),
        sequence_num INTEGER,
        session_id TEXT,
        num_page_views INTEGER,
        duration_seconds INTEGER,
        record_start_date TEXT,
        record_last_update TEXT,
        deleted INTEGER DEFAULT 0,
        dirty INTEGER DEFAULT 1
      )''');

    await batch.commit(noResult: true);
  }

  Future<void> _seedLookups(Database db) async {
    final batch = db.batch();

    batch.insert('arf_gender', {'gender_id': 1, 'gender_name': 'Male', 'gender_name_en': 'Male'});
    batch.insert('arf_gender', {'gender_id': 2, 'gender_name': 'Female', 'gender_name_en': 'Female'});
    batch.insert('arf_gender', {'gender_id': 3, 'gender_name': 'Other', 'gender_name_en': 'Other'});

    batch.insert('arf_marital_status', {'marital_status_id': 1, 'marital_status_name': 'Single', 'marital_status_name_en': 'Single'});
    batch.insert('arf_marital_status', {'marital_status_id': 2, 'marital_status_name': 'Married', 'marital_status_name_en': 'Married'});
    batch.insert('arf_marital_status', {'marital_status_id': 3, 'marital_status_name': 'Divorced', 'marital_status_name_en': 'Divorced'});
    batch.insert('arf_marital_status', {'marital_status_id': 4, 'marital_status_name': 'Widowed', 'marital_status_name_en': 'Widowed'});

    batch.insert('arf_age_group', {'age_group_id': 1, 'age_group_name': '0-17', 'age_group_name_en': '0-17', 'age_min': 0, 'age_max': 17});
    batch.insert('arf_age_group', {'age_group_id': 2, 'age_group_name': '18-30', 'age_group_name_en': '18-30', 'age_min': 18, 'age_max': 30});
    batch.insert('arf_age_group', {'age_group_id': 3, 'age_group_name': '31-45', 'age_group_name_en': '31-45', 'age_min': 31, 'age_max': 45});
    batch.insert('arf_age_group', {'age_group_id': 4, 'age_group_name': '46-60', 'age_group_name_en': '46-60', 'age_min': 46, 'age_max': 60});
    batch.insert('arf_age_group', {'age_group_id': 5, 'age_group_name': '60+', 'age_group_name_en': '60+', 'age_min': 61, 'age_max': 120});

    batch.insert('arf_lang', {'lang_id': 1, 'lang_name': 'English', 'lang_name_en': 'English', 'lang_alpha2': 'en', 'lang_alpha3': 'eng'});
    batch.insert('arf_lang', {'lang_id': 2, 'lang_name': 'Urdu', 'lang_name_en': 'Urdu', 'lang_alpha2': 'ur', 'lang_alpha3': 'urd'});

    batch.insert('arf_geo_country', {'country_id': 1, 'country_name': 'Pakistan', 'country_name_en': 'Pakistan', 'iso3166_1_alpha2': 'PK', 'iso3166_1_alpha3': 'PAK', 'iso3166_1_num3': '586', 'fips10_4_code': 'PK'});
    batch.insert('arf_geo_country', {'country_id': 2, 'country_name': 'Canada', 'country_name_en': 'Canada', 'iso3166_1_alpha2': 'CA', 'iso3166_1_alpha3': 'CAN', 'iso3166_1_num3': '124', 'fips10_4_code': 'CA'});
    batch.insert('arf_geo_country', {'country_id': 3, 'country_name': 'United States', 'country_name_en': 'United States', 'iso3166_1_alpha2': 'US', 'iso3166_1_alpha3': 'USA', 'iso3166_1_num3': '840', 'fips10_4_code': 'US'});
    batch.insert('arf_geo_country', {'country_id': 4, 'country_name': 'United Kingdom', 'country_name_en': 'United Kingdom', 'iso3166_1_alpha2': 'GB', 'iso3166_1_alpha3': 'GBR', 'iso3166_1_num3': '826', 'fips10_4_code': 'UK'});
    batch.insert('arf_geo_country', {'country_id': 5, 'country_name': 'India', 'country_name_en': 'India', 'iso3166_1_alpha2': 'IN', 'iso3166_1_alpha3': 'IND', 'iso3166_1_num3': '356', 'fips10_4_code': 'IN'});

    final regions = [
      [1, 1, 'Punjab', 'Punjab', 'PK-PB'],
      [2, 1, 'Sindh', 'Sindh', 'PK-SD'],
      [3, 1, 'Khyber Pakhtunkhwa', 'Khyber Pakhtunkhwa', 'PK-KP'],
      [4, 1, 'Balochistan', 'Balochistan', 'PK-BA'],
      [5, 1, 'Islamabad', 'Islamabad', 'PK-IS'],
      [6, 2, 'Ontario', 'Ontario', 'CA-ON'],
      [7, 3, 'California', 'California', 'US-CA'],
      [8, 4, 'England', 'England', 'GB-ENG'],
    ];
    for (final r in regions) {
      batch.insert('arf_geo_region', {
        'region_id': r[0],
        'country_id': r[1],
        'region_name': r[2],
        'region_name_en': r[3],
        'iso3166_2_code': r[4],
      });
    }

    await batch.commit(noResult: true);
  }

  // ---------------------------------------------------------------------------
  // Generic helpers
  // ---------------------------------------------------------------------------

  /// Inserts a row. For sync tables, adds uuid, timestamps and marks dirty.
  Future<int> insertRow(String table, Map<String, dynamic> values, {bool dirty = true}) async {
    final dbc = await db;
    final data = Map<String, dynamic>.from(values);
    if (syncTables.contains(table)) {
      data['uuid'] ??= newUuid();
      data['record_start_date'] ??= nowIso();
      data['record_last_update'] = nowIso();
      data['dirty'] = dirty ? 1 : 0;
    }
    return dbc.insert(table, data);
  }

  /// Updates a row by its numeric primary key.
  Future<int> updateRow(String table, String pkColumn, int id, Map<String, dynamic> values) async {
    final dbc = await db;
    final data = Map<String, dynamic>.from(values);
    if (syncTables.contains(table)) {
      data['record_last_update'] = nowIso();
      data['dirty'] = 1;
    }
    return dbc.update(table, data, where: '$pkColumn = ?', whereArgs: [id]);
  }

  /// Soft deletes a sync table row, hard deletes lookup rows.
  Future<void> deleteRow(String table, String pkColumn, int id) async {
    final dbc = await db;
    if (syncTables.contains(table)) {
      await dbc.update(
        table,
        {'deleted': 1, 'dirty': 1, 'record_last_update': nowIso()},
        where: '$pkColumn = ?',
        whereArgs: [id],
      );
    } else {
      await dbc.delete(table, where: '$pkColumn = ?', whereArgs: [id]);
    }
  }

  Future<List<Map<String, dynamic>>> listActive(String table, {String? orderBy}) async {
    final dbc = await db;
    return dbc.query(table, where: 'deleted = 0', orderBy: orderBy);
  }

  Future<List<Map<String, dynamic>>> listLookup(String table, {String? orderBy}) async {
    final dbc = await db;
    return dbc.query(table, orderBy: orderBy);
  }

  Future<Map<String, dynamic>?> findById(String table, String pkColumn, int id) async {
    final dbc = await db;
    final rows = await dbc.query(table, where: '$pkColumn = ? AND deleted = 0', whereArgs: [id], limit: 1);
    return rows.isEmpty ? null : rows.first;
  }

  Future<int> countActive(String table) async {
    final dbc = await db;
    final result = await dbc.rawQuery('SELECT COUNT(*) AS c FROM $table WHERE deleted = 0');
    return (result.first['c'] as int?) ?? 0;
  }

  Future<int> countPendingSync() async {
    final dbc = await db;
    var total = 0;
    for (final t in syncTables) {
      final result = await dbc.rawQuery('SELECT COUNT(*) AS c FROM $t WHERE dirty = 1');
      total += (result.first['c'] as int?) ?? 0;
    }
    return total;
  }
}
