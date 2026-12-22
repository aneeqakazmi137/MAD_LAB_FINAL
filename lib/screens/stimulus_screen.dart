import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';

import '../db/app_database.dart';

class StimulusScreen extends StatefulWidget {
  const StimulusScreen({super.key});

  @override
  State<StimulusScreen> createState() => _StimulusScreenState();
}

class _StimulusScreenState extends State<StimulusScreen> {
  List<Map<String, dynamic>> _groups = [];
  List<Map<String, dynamic>> _stimuli = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final appDb = AppDatabase.instance;
    final groups = await appDb.listActive('arf_stimgrp', orderBy: 'name');
    final stimuli = await appDb.listActive('arf_stimulus', orderBy: 'stimulus_name');
    if (!mounted) return;
    setState(() {
      _groups = groups;
      _stimuli = stimuli;
      _loading = false;
    });
  }

  Future<void> _addGroup() async {
    final name = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Stimulus Group'),
        content: TextField(
          controller: name,
          decoration: const InputDecoration(labelText: 'Group name'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              final text = name.text.trim();
              if (text.isEmpty) return;
              // ERD fields: name, hash_value, length
              final hash = sha256.convert(utf8.encode(text)).toString();
              await AppDatabase.instance.insertRow('arf_stimgrp', {
                'name': text,
                'hash_value': hash,
                'length': text.length,
              });
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true) await _load();
  }

  Future<void> _editMembers(Map<String, dynamic> group) async {
    final db = await AppDatabase.instance.db;
    final groupId = group['stimgrp_id'] as int;
    final current = await db.query('arf_stimgrp_mbs', where: 'stimgrp_id = ?', whereArgs: [groupId]);
    final selected = current.map((r) => r['stimulus_id'] as int).toSet();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text('Stimuli in "${group['name']}"'),
          content: SizedBox(
            width: 320,
            child: _stimuli.isEmpty
                ? const Text('No stimuli yet. Add stimuli in the Stimuli tab first.')
                : ListView(
                    shrinkWrap: true,
                    children: [
                      for (final s in _stimuli)
                        CheckboxListTile(
                          title: Text(s['stimulus_name'] as String),
                          value: selected.contains(s['stimulus_id'] as int),
                          onChanged: (v) => setLocal(() {
                            if (v == true) {
                              selected.add(s['stimulus_id'] as int);
                            } else {
                              selected.remove(s['stimulus_id'] as int);
                            }
                          }),
                        ),
                    ],
                  ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                await db.delete('arf_stimgrp_mbs', where: 'stimgrp_id = ?', whereArgs: [groupId]);
                for (final sid in selected) {
                  await db.insert('arf_stimgrp_mbs', {'stimgrp_id': groupId, 'stimulus_id': sid});
                }
                await AppDatabase.instance.updateRow('arf_stimgrp', 'stimgrp_id', groupId, {'length': selected.length});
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

  Future<void> _addStimulus() async {
    final name = TextEditingController();
    final desc = TextEditingController();
    final type = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Stimulus'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(controller: name, decoration: const InputDecoration(labelText: 'Stimulus name')),
              const SizedBox(height: 8),
              TextField(controller: desc, decoration: const InputDecoration(labelText: 'Description')),
              const SizedBox(height: 8),
              TextField(controller: type, decoration: const InputDecoration(labelText: 'Type')),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(
            onPressed: () async {
              if (name.text.trim().isEmpty) return;
              await AppDatabase.instance.insertRow('arf_stimulus', {
                'stimulus_name': name.text.trim(),
                'stimulus_desc': desc.text.trim(),
                'stimulus_type': type.text.trim(),
              });
              if (ctx.mounted) Navigator.pop(ctx, true);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved == true) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Stimuli'),
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Stimulus Groups'),
              Tab(text: 'Stimuli'),
            ],
          ),
        ),
        body: _loading
            ? const Center(child: CircularProgressIndicator())
            : TabBarView(
                children: [
                  Scaffold(
                    floatingActionButton: FloatingActionButton.extended(
                      onPressed: _addGroup,
                      icon: const Icon(Icons.add),
                      label: const Text('Add Group'),
                    ),
                    body: _groups.isEmpty
                        ? const Center(child: Text('No stimulus groups yet.'))
                        : ListView.builder(
                            itemCount: _groups.length,
                            itemBuilder: (ctx, i) {
                              final g = _groups[i];
                              return ListTile(
                                leading: const Icon(Icons.folder),
                                title: Text(g['name'] as String),
                                subtitle: Text('Hash: ${g['hash_value'] ?? '-'}'),
                                trailing: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    IconButton(
                                      tooltip: 'Edit stimuli',
                                      icon: const Icon(Icons.checklist),
                                      onPressed: () => _editMembers(g),
                                    ),
                                    IconButton(
                                      icon: const Icon(Icons.delete),
                                      onPressed: () async {
                                        await AppDatabase.instance
                                            .deleteRow('arf_stimgrp', 'stimgrp_id', g['stimgrp_id'] as int);
                                        await _load();
                                      },
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                  ),
                  Scaffold(
                    floatingActionButton: FloatingActionButton.extended(
                      onPressed: _addStimulus,
                      icon: const Icon(Icons.add),
                      label: const Text('Add Stimulus'),
                    ),
                    body: _stimuli.isEmpty
                        ? const Center(child: Text('No stimuli yet.'))
                        : ListView.builder(
                            itemCount: _stimuli.length,
                            itemBuilder: (ctx, i) {
                              final s = _stimuli[i];
                              return ListTile(
                                leading: const Icon(Icons.star),
                                title: Text(s['stimulus_name'] as String),
                                subtitle: Text('${s['stimulus_desc'] ?? ''}\nType: ${s['stimulus_type'] ?? '-'}'),
                                trailing: IconButton(
                                  icon: const Icon(Icons.delete),
                                  onPressed: () async {
                                    await AppDatabase.instance
                                        .deleteRow('arf_stimulus', 'stimulus_id', s['stimulus_id'] as int);
                                    await _load();
                                  },
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
      ),
    );
  }
}
