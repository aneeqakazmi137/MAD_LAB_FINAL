import 'package:flutter/material.dart';

import '../db/app_database.dart';

class LookupsScreen extends StatefulWidget {
  const LookupsScreen({super.key});

  @override
  State<LookupsScreen> createState() => _LookupsScreenState();
}

class _LookupsScreenState extends State<LookupsScreen> {
  Map<String, List<Map<String, dynamic>>> _tables = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = AppDatabase.instance;
    final result = <String, List<Map<String, dynamic>>>{
      'Genders (ARF_GENDER)': await db.listLookup('arf_gender', orderBy: 'gender_id'),
      'Marital status (ARF_MARITAL_STATUS)': await db.listLookup('arf_marital_status', orderBy: 'marital_status_id'),
      'Age groups (ARF_AGE_GROUP)': await db.listLookup('arf_age_group', orderBy: 'age_group_id'),
      'Countries (ARF_GEO_COUNTRY)': await db.listLookup('arf_geo_country', orderBy: 'country_id'),
      'Regions (ARF_GEO_REGION)': await db.listLookup('arf_geo_region', orderBy: 'region_name'),
      'Languages (ARF_LANG)': await db.listLookup('arf_lang', orderBy: 'lang_id'),
    };
    if (mounted) setState(() => _tables = result);
  }

  String _title(String table, Map<String, dynamic> row) {
    switch (table) {
      case 'Genders (ARF_GENDER)':
        return row['gender_name'] as String;
      case 'Marital status (ARF_MARITAL_STATUS)':
        return row['marital_status_name'] as String;
      case 'Age groups (ARF_AGE_GROUP)':
        return row['age_group_name'] as String;
      case 'Countries (ARF_GEO_COUNTRY)':
        return '${row['country_name']} (${row['iso3166_1_alpha3']})';
      case 'Regions (ARF_GEO_REGION)':
        return '${row['region_name']} (${row['iso3166_2_code'] ?? ''})';
      case 'Languages (ARF_LANG)':
        return '${row['lang_name']} (${row['lang_alpha2']})';
    }
    return row.toString();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lookup Tables')),
      body: ListView(
        children: [
          for (final entry in _tables.entries)
            ExpansionTile(
              title: Text('${entry.key} - ${entry.value.length} rows'),
              children: [
                for (final row in entry.value)
                  ListTile(dense: true, title: Text(_title(entry.key, row))),
              ],
            ),
        ],
      ),
    );
  }
}
