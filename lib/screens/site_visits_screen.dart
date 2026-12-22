import 'package:flutter/material.dart';

import '../db/app_database.dart';
import '../services/auth_service.dart';
import 'demographic_dialog.dart';

class SiteVisitsScreen extends StatefulWidget {
  const SiteVisitsScreen({super.key});

  @override
  State<SiteVisitsScreen> createState() => _SiteVisitsScreenState();
}

class _SiteVisitsScreenState extends State<SiteVisitsScreen> {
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
      SELECT v.*, s.name AS site_name, e.name AS entry_name, x.name AS exit_name
      FROM arf_site_visit v
      LEFT JOIN arf_site s ON s.site_id = v.site_id
      LEFT JOIN arf_site e ON e.site_id = v.entry_site_id
      LEFT JOIN arf_site x ON x.site_id = v.exit_site_id
      WHERE v.deleted = 0
      ORDER BY v.site_visit_id DESC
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

    final siteIds = sites.map((s) => s['site_id'] as int).toList();
    int? siteId = siteIds.first;
    int? entrySiteId = siteIds.first;
    int? exitSiteId = siteIds.first;
    int? demographicId = demographics.isEmpty ? null : demographics.first['demographic_id'] as int;
    int? groupId;
    int? visitorId = AuthService.instance.currentUser?['user_id'] as int?;
    final sequenceController = TextEditingController(text: '1');
    final durationController = TextEditingController(text: '0');
    final pagesController = TextEditingController(text: '1');
    final sessionController = TextEditingController();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) {
          List<DropdownMenuItem<int>> siteItems() => sites
              .map((s) => DropdownMenuItem<int>(value: s['site_id'] as int, child: Text(s['name'] as String)))
              .toList();
          return AlertDialog(
            title: const Text('New Site Visit'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<int>(
                    initialValue: siteId,
                    decoration: const InputDecoration(labelText: 'Site'),
                    items: siteItems(),
                    onChanged: (v) => setLocal(() => siteId = v),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int>(
                    initialValue: entrySiteId,
                    decoration: const InputDecoration(labelText: 'Entry site'),
                    items: siteItems(),
                    onChanged: (v) => setLocal(() => entrySiteId = v),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int>(
                    initialValue: exitSiteId,
                    decoration: const InputDecoration(labelText: 'Exit site'),
                    items: siteItems(),
                    onChanged: (v) => setLocal(() => exitSiteId = v),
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
                    initialValue: visitorId,
                    decoration: const InputDecoration(labelText: 'Visitor (user)'),
                    items: users
                        .map((u) => DropdownMenuItem<int>(
                              value: u['user_id'] as int,
                              child: Text('${u['login']} (${u['first_name'] ?? ''} ${u['last_name'] ?? ''})'),
                            ))
                        .toList(),
                    onChanged: (v) => setLocal(() => visitorId = v),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: sequenceController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Sequence number'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: durationController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Duration (seconds)'),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: pagesController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Number of page views'),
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
                  await AppDatabase.instance.insertRow('arf_site_visit', {
                    'start_timestamp': now,
                    'start_visit_timestamp': now,
                    'site_id': siteId,
                    'entry_site_id': entrySiteId,
                    'exit_site_id': exitSiteId,
                    'demographic_id': demographicId,
                    'stimgrp_id': groupId,
                    'visitor_id': visitorId,
                    'sequence_num': int.tryParse(sequenceController.text),
                    'duration_seconds': int.tryParse(durationController.text),
                    'num_page_views': int.tryParse(pagesController.text),
                    'session_id': sessionController.text.trim().isEmpty
                        ? AppDatabase.newUuid()
                        : sessionController.text.trim(),
                  });
                  if (ctx.mounted) Navigator.pop(ctx, true);
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );
    if (saved == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Site Visits (ARF_SITE_VISIT)')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openForm,
        icon: const Icon(Icons.add),
        label: const Text('New Visit'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _rows.isEmpty
              ? const Center(child: Text('No site visits yet.'))
              : ListView.builder(
                  itemCount: _rows.length,
                  itemBuilder: (ctx, i) {
                    final v = _rows[i];
                    return ListTile(
                      leading: const Icon(Icons.directions_walk),
                      title: Text('Visit #${v['site_visit_id']} - ${v['site_name'] ?? 'No site'}'),
                      subtitle: Text(
                        'Entry: ${v['entry_name'] ?? '-'} | Exit: ${v['exit_name'] ?? '-'}\n'
                        'Duration: ${v['duration_seconds'] ?? 0}s | Pages: ${v['num_page_views'] ?? 0}\n'
                        'Synced: ${v['dirty'] == 0 ? 'Yes' : 'Pending'}',
                      ),
                      isThreeLine: true,
                      trailing: IconButton(
                        icon: const Icon(Icons.delete),
                        onPressed: () async {
                          await AppDatabase.instance
                              .deleteRow('arf_site_visit', 'site_visit_id', v['site_visit_id'] as int);
                          await _load();
                        },
                      ),
                    );
                  },
                ),
    );
  }
}
