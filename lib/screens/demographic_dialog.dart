import 'package:flutter/material.dart';

import '../db/app_database.dart';

/// Opens a small form to create an ARF_DEMOGRAPHIC row.
/// Returns the new demographic_id, or null if cancelled.
Future<int?> showDemographicDialog(BuildContext context) async {
  final appDb = AppDatabase.instance;
  final genders = await appDb.listLookup('arf_gender', orderBy: 'gender_id');
  final ageGroups = await appDb.listLookup('arf_age_group', orderBy: 'age_group_id');
  final marital = await appDb.listLookup('arf_marital_status', orderBy: 'marital_status_id');
  final regions = await appDb.listLookup('arf_geo_region', orderBy: 'region_name');

  int? genderId;
  int? ageGroupId;
  int? maritalId;
  int? regionId;

  if (!context.mounted) return null;
  return showDialog<int>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        title: const Text('New Demographic'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<int>(
                initialValue: genderId,
                decoration: const InputDecoration(labelText: 'Gender'),
                items: genders
                    .map((g) => DropdownMenuItem<int>(value: g['gender_id'] as int, child: Text(g['gender_name'] as String)))
                    .toList(),
                onChanged: (v) => setLocal(() => genderId = v),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                initialValue: ageGroupId,
                decoration: const InputDecoration(labelText: 'Age group'),
                items: ageGroups
                    .map((a) => DropdownMenuItem<int>(value: a['age_group_id'] as int, child: Text(a['age_group_name'] as String)))
                    .toList(),
                onChanged: (v) => setLocal(() => ageGroupId = v),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                initialValue: maritalId,
                decoration: const InputDecoration(labelText: 'Marital status'),
                items: marital
                    .map((m) =>
                        DropdownMenuItem<int>(value: m['marital_status_id'] as int, child: Text(m['marital_status_name'] as String)))
                    .toList(),
                onChanged: (v) => setLocal(() => maritalId = v),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<int>(
                initialValue: regionId,
                decoration: const InputDecoration(labelText: 'Region'),
                items: regions
                    .map((r) => DropdownMenuItem<int>(value: r['region_id'] as int, child: Text(r['region_name'] as String)))
                    .toList(),
                onChanged: (v) => setLocal(() => regionId = v),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final id = await AppDatabase.instance.insertRow('arf_demographic', {
                'gender_id': genderId,
                'age_group_id': ageGroupId,
                'marital_status_id': maritalId,
                'region_id': regionId,
              });
              if (ctx.mounted) Navigator.pop(ctx, id);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}
