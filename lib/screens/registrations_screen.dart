import 'package:flutter/material.dart';

import '../db/app_database.dart';
import '../services/auth_service.dart';
import 'demographic_dialog.dart';

class RegistrationsScreen extends StatefulWidget {
  const RegistrationsScreen({super.key});

  @override
  State<RegistrationsScreen> createState() => _RegistrationsScreenState();
}

class _RegistrationsScreenState extends State<RegistrationsScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final db = await AppDatabase.instance.db;
    final rows = await db.rawQuery('''
      SELECT r.*, s.name AS site_name, g.gender_name AS gender_name
      FROM arf_registration r
      LEFT JOIN arf_site s ON s.site_id = r.site_id
      LEFT JOIN arf_demographic d ON d.demographic_id = r.demographic_id
      LEFT JOIN arf_gender g ON g.gender_id = d.gender_id
      WHERE r.deleted = 0
      ORDER BY r.registration_id DESC
    ''');
    if (!mounted) return;
    setState(() {
      _rows = rows;
      _loading = false;
    });
  }

  Future<void> _openForm() async {
    final appDb = AppDatabase.instance;
    final sites = await appDb.listActive('arf_site', orderBy: 'name');
    var demographics = await appDb.listActive('arf_demographic', orderBy: 'demographic_id DESC');
    final groups = await appDb.listActive('arf_stimgrp', orderBy: 'name');
    final users = await appDb.listActive('arf_user', orderBy: 'login');

    if (sites.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Add at least one site first.')),
        );
      }
      return;
    }
    if (!mounted) return;

    int? siteId = sites.first['site_id'] as int;
    int? demographicId = demographics.isEmpty ? null : demographics.first['demographic_id'] as int;
    int? groupId;
    int? registrarId = AuthService.instance.currentUser?['user_id'] as int?;
    final sessionController = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: const Text('New Registration'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: siteId,
                  decoration: const InputDecoration(labelText: 'Site'),
                  items: sites
                      .map((s) => DropdownMenuItem<int>(value: s['site_id'] as int, child: Text(s['name'] as String)))
                      .toList(),
                  onChanged: (v) => setLocal(() => siteId = v),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        initialValue: demographicId,
                        decoration: const InputDecoration(labelText: 'Demographic'),
                        items: demographics
                            .map((d) => DropdownMenuItem<int>(
                                  value: d['demographic_id'] as int,
                                  child: Text('Demographic #${d['demographic_id']}'),
                                ))
                            .toList(),
                        onChanged: (v) => setLocal(() => demographicId = v),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Add demographic',
                      icon: const Icon(Icons.add_circle_outline),
                      onPressed: () async {
                        final newId = await showDemographicDialog(ctx);
                        if (newId != null) {
                          demographics = await appDb.listActive('arf_demographic', orderBy: 'demographic_id DESC');
                          setLocal(() => demographicId = newId);
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: groupId,
                  decoration: const InputDecoration(labelText: 'Stimulus group (optional)'),
                  items: groups
                      .map((g) => DropdownMenuItem<int>(value: g['stimgrp_id'] as int, child: Text(g['name'] as String)))
                      .toList(),
                  onChanged: (v) => setLocal(() => groupId = v),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: registrarId,
                  decoration: const InputDecoration(labelText: 'Registrar (user)'),
                  items: users
                      .map((u) => DropdownMenuItem<int>(
                            value: u['user_id'] as int,
                            child: Text('${u['login']} (${u['first_name'] ?? ''} ${u['last_name'] ?? ''})'),
                          ))
                      .toList(),
                  onChanged: (v) => setLocal(() => registrarId = v),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: sessionController,
                  decoration: const InputDecoration(labelText: 'Session ID (optional)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (siteId == null) return;
                final now = DateTime.now().toUtc().toIso8601String();
                await AppDatabase.instance.insertRow('arf_registration', {
                  'registration_timestamp': now,
                  'site_id': siteId,
                  'demographic_id': demographicId,
                  'stimgrp_id': groupId,
                  'registrar_id': registrarId,
                  'registrant_id': registrarId,
                  'session_id': sessionController.text.trim().isEmpty ? AppDatabase.newUuid() : sessionController.text.trim(),
                });
                if (ctx.mounted) Navigator.pop(ctx, true);
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Registrations (ARF_REGISTRATION)')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openForm,
        icon: const Icon(Icons.add),
        label: const Text('New Registration'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _rows.isEmpty
              ? const Center(child: Text('No registrations yet.'))
              : ListView.builder(
                  itemCount: _rows.length,
                  itemBuilder: (ctx, i) {
                    final r = _rows[i];
                    return ListTile(
                      leading: const Icon(Icons.how_to_reg),
                      title: Text('Registration #${r['registration_id']} - ${r['site_name'] ?? 'No site'}'),
                      subtitle: Text(
                        'Demographic #${r['demographic_id'] ?? '-'} (${r['gender_name'] ?? 'unknown'})\n'
                        'Time: ${AppDatabase.formatTs(r['registration_timestamp'])}\n'
                        'Synced: ${r['dirty'] == 0 ? 'Yes' : 'Pending'}',
                      ),
                      isThreeLine: true,
                      trailing: IconButton(
                        icon: const Icon(Icons.delete),
                        onPressed: () async {
                          await AppDatabase.instance
                              .deleteRow('arf_registration', 'registration_id', r['registration_id'] as int);
                          await _load();
                        },
                      ),
                    );
                  },
                ),
    );
  }
}
