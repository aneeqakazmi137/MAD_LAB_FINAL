import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mad_lab_final/db/app_database.dart';
import 'package:mad_lab_final/services/auth_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AppDatabase.initFactory();
    final dir = await Directory.systemTemp.createTemp('arf_test_');
    await AppDatabase.instance.openAt('${dir.path}/test.db');
  });

  tearDownAll(() async {
    await AppDatabase.instance.close();
  });

  test('lookup tables are seeded', () async {
    final db = await AppDatabase.instance.db;
    expect((await db.query('arf_gender')).length, 3);
    expect((await db.query('arf_marital_status')).length, 4);
    expect((await db.query('arf_age_group')).length, 5);
    expect((await db.query('arf_geo_country')).length, 5);
    expect((await db.query('arf_geo_region')).length, 8);
    expect((await db.query('arf_lang')).length, 2);
  });

  test('register and offline login work', () async {
    final err = await AuthService.instance.register(
      firstName: 'Aneeqa',
      lastName: 'Kazmi',
      login: 'aneeqa',
      email: 'aneeqa@example.com',
      password: 'secret123',
    );
    expect(err, isNull);
    expect(AuthService.instance.currentUser?['login'], 'aneeqa');

    // Duplicate login is rejected.
    final dup = await AuthService.instance.register(
      firstName: 'Other',
      lastName: 'User',
      login: 'aneeqa',
      email: 'other@example.com',
      password: 'secret123',
    );
    expect(dup, isNotNull);

    await AuthService.instance.logout();
    expect(AuthService.instance.currentUser, isNull);

    // Wrong password fails.
    expect(await AuthService.instance.login('aneeqa', 'wrongpass'), isNotNull);

    // Correct password works offline.
    expect(await AuthService.instance.login('aneeqa', 'secret123'), isNull);
    expect(AuthService.instance.currentUser?['first_name'], 'Aneeqa');

    // Session can be restored.
    AuthService.instance.currentUser = null;
    expect(await AuthService.instance.restoreSession(), isTrue);
  });

  test('CRUD on ERD tables and dirty flag for sync', () async {
    final appDb = AppDatabase.instance;
    final siteId = await appDb.insertRow('arf_site', {'name': 'Clinic A', 'name_en': 'Clinic A'});
    expect(await appDb.countActive('arf_site'), 1);

    await appDb.updateRow('arf_site', 'site_id', siteId, {'name': 'Clinic B'});
    expect((await appDb.findById('arf_site', 'site_id', siteId))?['name'], 'Clinic B');
    expect((await appDb.findById('arf_site', 'site_id', siteId))?['dirty'], 1);

    final demoId = await appDb.insertRow('arf_demographic', {
      'gender_id': 1,
      'age_group_id': 2,
      'marital_status_id': 1,
      'region_id': 1,
    });
    final groupId = await appDb.insertRow('arf_stimgrp', {'name': 'Group 1', 'hash_value': 'abc', 'length': 1});
    final stimId = await appDb.insertRow('arf_stimulus', {'stimulus_name': 'Stimulus 1'});
    final db = await appDb.db;
    await db.insert('arf_stimgrp_mbs', {'stimgrp_id': groupId, 'stimulus_id': stimId});

    final regId = await appDb.insertRow('arf_registration', {
      'registration_timestamp': AppDatabase.nowIso(),
      'site_id': siteId,
      'demographic_id': demoId,
      'stimgrp_id': groupId,
    });
    expect(await appDb.countActive('arf_registration'), 1);

    final visitId = await appDb.insertRow('arf_site_visit', {
      'start_timestamp': AppDatabase.nowIso(),
      'site_id': siteId,
      'entry_site_id': siteId,
      'exit_site_id': siteId,
      'demographic_id': demoId,
      'stimgrp_id': groupId,
      'duration_seconds': 30,
    });
    expect(await appDb.countActive('arf_site_visit'), 1);

    // Registration links to visit through foreign key.
    await appDb.updateRow('arf_registration', 'registration_id', regId, {'site_visit_id': visitId});

    // Soft delete.
    await appDb.deleteRow('arf_site_visit', 'site_visit_id', visitId);
    expect(await appDb.countActive('arf_site_visit'), 0);
    expect(await appDb.countPendingSync(), greaterThan(0));

    // Foreign key check: inserting a site with bad region is fine because FK is on demographic.
    expect(
      () => appDb.insertRow('arf_registration', {'site_id': 99999}),
      throwsA(anything),
    );
  });
}
