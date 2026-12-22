# ARF Health Records App - Flutter Lab Final

Mobile Applications Development - Lab Final
 Syeda Aneeqa Ijaz Kazmi
 FA24-BCS-156

## 1. Introduction

This project is a Flutter application based on the ERD given in the Lab Final PDF.
The ERD is the ARF (Assessment and Research Framework) database schema. It has
tables for users, organisations, sites, demographics, stimulus groups, stimuli,
registrations and site visits, plus lookup tables such as gender, marital
status, age group, language, country and region.

The app keeps all data in a local SQLite database on the device, so it works
without the internet. When the internet is available, the app connects to
Supabase for online login and data sync.

## 2. Objectives

- Build a Flutter app from the given ERD.
- Implement the main ERD tables and their relationships in SQLite.
- Provide user authentication (register, login, logout, session restore).
- Support offline use with a local database.
- Support online use with Supabase (auth and sync).
- Keep the UI simple and functional.
- Write clear documentation (README and DOCX).

## 3. Technologies Used

- Flutter 3.50.3 / Dart 3.14.3
- SQLite through `sqflite` (Android) and `sqflite_common_ffi` (Windows/Linux/macOS)
- Supabase (`supabase_flutter`) for online authentication and sync
- `shared_preferences` for saving the session and last sync time
- `crypto` for SHA-256 password hashing
- `path` and `path_provider` for the database file path

## 4. Main Features

- Register a new account with input validation.
- Login with login name or email, online or offline.
- Logout and saved session restore.
- Home dashboard with online status, counts and pending sync count.
- Sites module (ARF_SITE): add, edit, delete, enable/disable.
- Registrations module (ARF_REGISTRATION): add and delete registrations,
  link a site, demographic, stimulus group and registrar.
- Site Visits module (ARF_SITE_VISIT): add and delete visits with entry site,
  exit site, demographic, stimulus group, visitor, duration and page views.
- Stimulus Groups and Stimuli (ARF_STIMGRP, ARF_STIMULUS, ARF_STIMGRP_MBS):
  add groups and stimuli, and link stimuli to a group.
- Lookup tables screen (read only): gender, marital status, age groups,
  countries, regions and languages.
- Manual "Sync now" button with a status message.

## 5. Database Explanation

The local database file is `arf_lab.db`. It is created on first run.
The schema follows the ERD. Main tables:

| ERD Table | Purpose | Key fields |
|---|---|---|
| ARF_USER | App users and login | user_id (PK), login, email, password_hash, lang_id (FK), organization_id (FK) |
| ARF_ORG | Organisation | org_id (PK), org_name |
| ARF_SITE | Site / clinic | site_id (PK), name, description, enabled, language fields |
| ARF_DEMOGRAPHIC | Person details | demographic_id (PK), gender_id (FK), age_group_id (FK), marital_status_id (FK), region_id (FK) |
| ARF_STIMULUS | Stimulus | stimulus_id (PK), stimulus_name, stimulus_desc, stimulus_type |
| ARF_STIMGRP | Stimulus group | stimgrp_id (PK), name, hash_value, length |
| ARF_STIMGRP_MBS | Group has stimuli (many to many) | stimgrp_id (PK, FK), stimulus_id (PK, FK) |
| ARF_REGISTRATION | Registration of a person at a site | registration_id (PK), site_id (FK), demographic_id (FK), registrant_id (FK), registrar_id (FK), stimgrp_id (FK), site_visit_id (FK), registration_timestamp |
| ARF_SITE_VISIT | A visit on a site | site_visit_id (PK), site_id (FK), entry_site_id (FK), exit_site_id (FK), demographic_id (FK), stimgrp_id (FK), visitor_id (FK), duration_seconds, num_page_views |
| ARF_GENDER, ARF_MARITAL_STATUS, ARF_AGE_GROUP, ARF_LANG, ARF_GEO_COUNTRY, ARF_GEO_REGION | Lookup tables | Seeded on first run |

Relationships:

- One ARF_GEO_COUNTRY has many ARF_GEO_REGION rows.
- One ARF_DEMOGRAPHIC references one gender, age group, marital status and region.
- One ARF_REGISTRATION references one site, demographic, stimulus group, registrant and registrar.
- One ARF_SITE_VISIT references a site, entry site, exit site, demographic, stimulus group and visitor.
- ARF_STIMGRP and ARF_STIMULUS have a many to many relation through ARF_STIMGRP_MBS.
- One ARF_USER references a language, gender, marital status, region and organisation.

Simplified parts of the ERD (decided because of time limit):

- The calendar and time dimension tables (ARF_TIME_DAY, ARF_TIME_WEEK, ARF_TIME_HOUR,
  ARF_TIME_TOD, ARF_CAL_* and others) are not created as separate tables.
  The day and time id columns (like registration_day_id, registration_time_id,
  start_day_id) are kept as plain integer columns, and full timestamps are stored
  as text. This keeps the main entities and relationships without the large
  time dimension.
- The many audit and helper tables in the ERD (for example ARF_SITE_VISIT_RESOURCE,
  ARF_PAGE_VIEW, ARF_STIMULUS_RESOURCE, ARF_ORG_ADDRESS and similar) are not
  implemented. The main entities needed for the app flow are implemented.

Every sync table has three extra columns that are not in the ERD:
`uuid` (unique id used for sync), `dirty` (1 = not synced yet) and
`record_last_update` / `record_start_date` (timestamps). `deleted` is used for
soft delete.

## 6. Online and Offline Functionality

### Offline

- All data is saved in the local SQLite database.
- Login, register, sites, registrations, visits and stimuli all work with no internet.
- New and changed rows are marked `dirty = 1`.
- Login state is saved in shared preferences and restored at startup.

### Online (Supabase)

- Online login uses Supabase Auth (email and password).
- Online data is stored in one Supabase table `arf_records`:
  `id` (text, `table:uuid`), `user_id` (uuid, default `auth.uid()`),
  `table_name` (text), `data` (jsonb), `updated_at` (timestamptz).
- Row level security is enabled, so each user sees only their own rows.
- "Sync now" pushes all dirty rows, marks them clean, then pulls rows changed
  after the last sync time.
- When Supabase is not configured or the internet is down, the app stays in
  offline mode and shows a message. No data is lost.

Setup steps:

1. Create a free project at https://supabase.com.
2. In Authentication > Providers > Email, turn off "Confirm email" so sign up
   works immediately in the lab demo.
3. Open the SQL editor and run:

```sql
create table if not exists public.arf_records (
  id text primary key,
  user_id uuid not null references auth.users(id) on delete cascade
    default auth.uid(),
  table_name text not null,
  data jsonb not null,
  updated_at timestamptz not null default now()
);
alter table public.arf_records enable row level security;
create policy "own rows select" on public.arf_records
  for select using (user_id = auth.uid());
create policy "own rows insert" on public.arf_records
  for insert with check (user_id = auth.uid());
create policy "own rows update" on public.arf_records
  for update using (user_id = auth.uid());
grant select, insert, update, delete on public.arf_records to authenticated;
```

4. In Project Settings > API, copy the Project URL and the publishable (anon public) key.
5. Put them in `lib/config/supabase_config.dart`:

```dart
class SupabaseConfig {
  static const String url = 'https://YOUR-PROJECT.supabase.co';
  static const String publishableKey = 'YOUR-PUBLISHABLE-KEY';
}
```

Note: If these values are left empty, the app runs offline only.

Known limitation: sync is last-write-wins by row and uses local integer ids for
foreign keys. On a second device, a pulled row whose related row does not exist
locally is skipped. For the lab demo (one device plus server copy) this works.

## 7. Authentication Explanation

- Register: first name, last name, login, email, password and confirm password
  are checked. Password must be at least 6 characters. Email must be valid.
  Duplicate login or email is rejected.
- Passwords are never stored in plain text. The app stores a SHA-256 hash in
  `arf_user.password_hash`.
- Login: the user can enter the login name or the email. The app first checks
  the local database, so login works offline.
- If the user is not on this device and Supabase is reachable, the app tries
  Supabase Auth and saves the user locally for later offline login.
- If Supabase is configured, the app also signs in to Supabase after local
  login so sync can run.
- Logout clears the saved session and signs out of Supabase.
- Session restore happens at startup from shared preferences.

Note: SHA-256 hashing of local password is simple for the lab. In a real
product, Supabase Auth handles password security and the local hash is only a
cache for offline login.

## 8. Project Folder Structure

```
MAD_LAB_FINAL/
|-- android/                 Android project files
|-- windows/                 Windows project files
|-- lib/
|   |-- main.dart            App start, Supabase init, startup gate
|   |-- config/
|   |   `-- supabase_config.dart   Supabase URL and anon key
|   |-- db/
|   |   `-- app_database.dart      SQLite schema, seed data, CRUD helpers
|   |-- services/
|   |   |-- auth_service.dart      Register, login, logout, session
|   |   `-- sync_service.dart      Supabase auth and sync
|   `-- screens/
|       |-- login_screen.dart
|       |-- register_screen.dart
|       |-- home_screen.dart
|       |-- sites_screen.dart
|       |-- registrations_screen.dart
|       |-- site_visits_screen.dart
|       |-- stimulus_screen.dart
|       |-- lookups_screen.dart
|       `-- demographic_dialog.dart
|-- test/
|   `-- db_auth_test.dart    Database, auth and CRUD tests
|-- pubspec.yaml
|-- README.md
`-- Documentation.docx       Lab documentation
```

## 9. Installation and Running Instructions

```bash
flutter pub get
flutter run            # choose a connected device or Windows
```

For Windows desktop:

```bash
flutter run -d windows
```

For Android, connect a phone or start an emulator and run `flutter run`.

Checks:

```bash
flutter analyze
flutter test
```

Note for Windows: if Flutter reports "Building with plugins requires symlink support", turn on
Developer Mode in Windows Settings (Settings > System > For developers), or run the app on an
Android device or emulator instead.

## 10. Required Dependencies

From `pubspec.yaml`:

- sqflite
- sqflite_common_ffi
- path
- path_provider
- shared_preferences
- supabase_flutter
- crypto
- cupertino_icons

## 11. How to Use the Application

1. Start the app. The login screen appears.
2. Tap "Create new account". Fill the form and tap Register.
3. On the home screen, check the online/offline status and pending sync count.
4. Open "Sites" and tap "Add Site" to create a site.
5. Open "Registrations" and tap "New Registration". Select a site, tap the
   plus icon to add a demographic, select a stimulus group and a registrar,
   then tap Save.
6. Open "Site Visits" and tap "New Visit". Fill the site, entry site, exit
   site, demographic, stimulus group and visitor, then tap Save.
7. Open "Stimulus Groups and Stimuli" to add groups and stimuli, then tap the
   checklist icon on a group to link stimuli to it.
8. Open "Lookups" to see the seeded lookup tables.
9. Tap "Sync now" on the home screen when online. The app shows how many
   records were sent and received.
10. Tap the logout icon in the app bar to log out.
