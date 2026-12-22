import 'package:flutter/material.dart';

import '../db/app_database.dart';
import '../services/auth_service.dart';
import '../services/sync_service.dart';
import 'login_screen.dart';
import 'lookups_screen.dart';
import 'registrations_screen.dart';
import 'site_visits_screen.dart';
import 'sites_screen.dart';
import 'stimulus_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _online = false;
  bool _syncing = false;
  int _sites = 0;
  int _registrations = 0;
  int _visits = 0;
  int _stimGroups = 0;
  int _pending = 0;
  String? _lastSync;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final db = AppDatabase.instance;
    final online = await SyncService.instance.isServerOnline();
    final sites = await db.countActive('arf_site');
    final regs = await db.countActive('arf_registration');
    final visits = await db.countActive('arf_site_visit');
    final groups = await db.countActive('arf_stimgrp');
    final pending = await db.countPendingSync();
    final lastSync = await SyncService.instance.lastSyncTime();
    if (!mounted) return;
    setState(() {
      _online = online;
      _sites = sites;
      _registrations = regs;
      _visits = visits;
      _stimGroups = groups;
      _pending = pending;
      _lastSync = lastSync;
    });
  }

  Future<void> _syncNow() async {
    setState(() => _syncing = true);
    final message = await SyncService.instance.syncAll();
    if (!mounted) return;
    setState(() => _syncing = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
    await _refresh();
  }

  Future<void> _open(Widget screen) async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    await _refresh();
  }

  Future<void> _logout() async {
    await AuthService.instance.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final user = AuthService.instance.currentUser;
    final name = '${user?['first_name'] ?? ''} ${user?['last_name'] ?? ''}'.trim();
    final displayName = name.isEmpty ? (user?['login']?.toString() ?? 'User') : name;

    return Scaffold(
      appBar: AppBar(
        title: const Text('ARF Health Records'),
        actions: [
          IconButton(tooltip: 'Logout', icon: const Icon(Icons.logout), onPressed: _logout),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _refresh,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text('Welcome, $displayName',
                style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(_online ? Icons.cloud_done : Icons.cloud_off, color: _online ? Colors.green : Colors.grey),
                const SizedBox(width: 8),
                Text(_online ? 'Online - Supabase reachable' : 'Offline - data saved on this device'),
              ],
            ),
            if (!SyncService.instance.isConfigured)
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text('Supabase is not configured. Add the URL and anon key in lib/config/supabase_config.dart.'),
              ),
            const SizedBox(height: 4),
            Text('Pending sync records: $_pending'),
            Text('Last sync: ${_lastSync == null ? 'Never' : AppDatabase.formatTs(_lastSync)}'),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _syncing ? null : _syncNow,
              icon: const Icon(Icons.sync),
              label: Text(_syncing ? 'Syncing...' : 'Sync now'),
            ),
            const SizedBox(height: 20),
            const Text('Data Summary', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                Chip(label: Text('Sites: $_sites')),
                Chip(label: Text('Registrations: $_registrations')),
                Chip(label: Text('Site Visits: $_visits')),
                Chip(label: Text('Stimulus Groups: $_stimGroups')),
              ],
            ),
            const SizedBox(height: 20),
            const Text('Modules', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            _menuTile('Sites', 'Create and manage ARF sites', Icons.place, () => _open(const SitesScreen())),
            _menuTile('Registrations', 'Register a person at a site', Icons.how_to_reg,
                () => _open(const RegistrationsScreen())),
            _menuTile('Site Visits', 'Track visits with stimulus groups', Icons.directions_walk,
                () => _open(const SiteVisitsScreen())),
            _menuTile('Stimulus Groups and Stimuli', 'Manage stimulus groups and their stimuli',
                Icons.category, () => _open(const StimulusScreen())),
            _menuTile('Lookups', 'Gender, marital status, age groups, regions, languages',
                Icons.list, () => _open(const LookupsScreen())),
          ],
        ),
      ),
    );
  }

  Widget _menuTile(String title, String subtitle, IconData icon, VoidCallback onTap) {
    return Card(
      child: ListTile(
        leading: Icon(icon),
        title: Text(title),
        subtitle: Text(subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }
}
