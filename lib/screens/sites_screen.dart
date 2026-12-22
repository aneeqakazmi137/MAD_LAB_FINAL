import 'package:flutter/material.dart';

import '../db/app_database.dart';

class SitesScreen extends StatefulWidget {
  const SitesScreen({super.key});

  @override
  State<SitesScreen> createState() => _SitesScreenState();
}

class _SitesScreenState extends State<SitesScreen> {
  List<Map<String, dynamic>> _sites = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final rows = await AppDatabase.instance.listActive('arf_site', orderBy: 'name');
    if (!mounted) return;
    setState(() {
      _sites = rows;
      _loading = false;
    });
  }

  Future<void> _openForm([Map<String, dynamic>? site]) async {
    final name = TextEditingController(text: site?['name'] ?? '');
    final nameEn = TextEditingController(text: site?['name_en'] ?? '');
    final desc = TextEditingController(text: site?['description'] ?? '');
    final homepage = TextEditingController(text: site?['home_page'] ?? '');
    bool enabled = (site?['enabled'] ?? 1) == 1;
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(site == null ? 'Add Site' : 'Edit Site'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Site name'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Name is required' : null,
                  ),
                  TextFormField(controller: nameEn, decoration: const InputDecoration(labelText: 'Name (English)')),
                  TextFormField(controller: desc, decoration: const InputDecoration(labelText: 'Description')),
                  TextFormField(controller: homepage, decoration: const InputDecoration(labelText: 'Home page')),
                  SwitchListTile(
                    title: const Text('Enabled'),
                    value: enabled,
                    onChanged: (v) => setLocal(() => enabled = v),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            FilledButton(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                final values = {
                  'name': name.text.trim(),
                  'name_en': nameEn.text.trim().isEmpty ? name.text.trim() : nameEn.text.trim(),
                  'description': desc.text.trim(),
                  'home_page': homepage.text.trim(),
                  'enabled': enabled ? 1 : 0,
                  'language_name': 'English',
                  'language_alpha2': 'en',
                  'language_alpha3': 'eng',
                };
                if (site == null) {
                  await AppDatabase.instance.insertRow('arf_site', values);
                } else {
                  await AppDatabase.instance.updateRow('arf_site', 'site_id', site['site_id'] as int, values);
                }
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

  Future<void> _delete(Map<String, dynamic> site) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete site?'),
        content: Text('Delete "${site['name']}"?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await AppDatabase.instance.deleteRow('arf_site', 'site_id', site['site_id'] as int);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cannot delete: this site is used by other records.')),
        );
        return;
      }
    }
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sites (ARF_SITE)')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openForm(),
        icon: const Icon(Icons.add),
        label: const Text('Add Site'),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _sites.isEmpty
              ? const Center(child: Text('No sites yet. Tap Add Site to create one.'))
              : ListView.builder(
                  itemCount: _sites.length,
                  itemBuilder: (ctx, i) {
                    final s = _sites[i];
                    return ListTile(
                      leading: Icon((s['enabled'] == 1) ? Icons.place : Icons.location_off),
                      title: Text(s['name'] as String),
                      subtitle: Text('${s['description'] ?? ''}\nEnabled: ${s['enabled'] == 1 ? 'Yes' : 'No'}'),
                      isThreeLine: true,
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(icon: const Icon(Icons.edit), onPressed: () => _openForm(s)),
                          IconButton(icon: const Icon(Icons.delete), onPressed: () => _delete(s)),
                        ],
                      ),
                    );
                  },
                ),
    );
  }
}
