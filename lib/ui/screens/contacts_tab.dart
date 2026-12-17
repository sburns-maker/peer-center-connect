import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import '../../core/models/directory_models.dart';
import '../../core/theme/app_theme.dart';

class ContactsTab extends StatefulWidget {
  final List<StaffMember> staff;
  final void Function(StaffMember member) onToggleFavorite;
  final void Function(String number, String name) onCall;

  const ContactsTab({
    super.key,
    required this.staff,
    required this.onToggleFavorite,
    required this.onCall,
  });

  @override
  State<ContactsTab> createState() => _ContactsTabState();
}

class _ContactsTabState extends State<ContactsTab> {
  static const _contactsChannel =
      MethodChannel('com.peercenter.connect/local_contacts');

  String _query = '';
  bool _favoritesOnly = false;
  bool _personalContactsEnabled = false;
  List<StaffMember> _localDeviceContacts = const [];

  Future<void> _togglePersonalContacts(bool enable) async {
    if (!enable) {
      setState(() {
        _personalContactsEnabled = false;
        _localDeviceContacts = const [];
      });
      return;
    }

    var granted = true;
    try {
      final status = await Permission.contacts.request();
      granted = status.isGranted;
    } catch (_) {
      // Widget test environments may not mount permission_handler platform channel.
      granted = false;
    }

    if (!granted) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
                'Contacts permission not granted. Personal contacts stay disabled.'),
          ),
        );
      }
      return;
    }

    var loaded = <StaffMember>[];
    try {
      final raw = await _contactsChannel
              .invokeMethod<List<dynamic>>('getLocalContacts') ??
          [];
      loaded = raw.whereType<Map<dynamic, dynamic>>().map((m) {
        final name = m['name']?.toString() ?? 'Contact';
        final number = m['number']?.toString() ?? '';
        return StaffMember(
          id: m['id']?.toString() ?? name,
          tenantId: 'local-device',
          name: name,
          extension: number,
          directDid: number,
          department: 'Personal Device Contact (Local)',
          officeName: 'On-Device',
          availability: StaffAvailability.offline,
          hasDeskPhone: false,
        );
      }).toList();
    } catch (_) {
      loaded = const [];
    }

    if (!mounted) return;
    setState(() {
      _personalContactsEnabled = true;
      _localDeviceContacts = loaded;
    });
  }

  @override
  Widget build(BuildContext context) {
    final combined = [
      ...widget.staff,
      if (_personalContactsEnabled) ..._localDeviceContacts,
    ];

    final filtered = combined.where((m) {
      if (_favoritesOnly && !m.isFavorite) return false;
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return m.name.toLowerCase().contains(q) ||
          m.extension.toLowerCase().contains(q) ||
          m.department.toLowerCase().contains(q) ||
          m.officeName.toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Contacts'),
        actions: [
          FilterChip(
            label: const Text('Favorites'),
            selected: _favoritesOnly,
            onSelected: (v) => setState(() => _favoritesOnly = v),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'Search staff, extension, or office...',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SwitchListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: const Text('Include personal device contacts'),
              subtitle: const Text(
                  'Permission-based, local only — never uploaded to Peer Center HQ or Wazo'),
              value: _personalContactsEnabled,
              onChanged: _togglePersonalContacts,
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
              itemCount: filtered.length,
              separatorBuilder: (_, __) => const SizedBox(height: 6),
              itemBuilder: (context, index) {
                final m = filtered[index];
                final isLocal = m.tenantId == 'local-device';
                final statusColor = _availabilityColor(m.availability);
                return Card(
                  margin: EdgeInsets.zero,
                  child: ListTile(
                    dense: true,
                    visualDensity: const VisualDensity(vertical: -2),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    leading: Stack(
                      children: [
                        CircleAvatar(
                          radius: 17,
                          backgroundColor:
                              AppTheme.primaryBlue.withValues(alpha: 0.14),
                          child: Text(
                            m.name.substring(0, 1).toUpperCase(),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppTheme.primaryBlue,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        if (!isLocal)
                          Positioned(
                            right: 0,
                            bottom: 0,
                            child: Container(
                              width: 10,
                              height: 10,
                              decoration: BoxDecoration(
                                color: statusColor,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Theme.of(context).cardColor,
                                  width: 1.5,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    title: Text(
                      m.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      isLocal
                          ? '${m.extension} · Local Only'
                          : 'Ext ${m.extension} · ${m.department} · ${m.officeName}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (!isLocal)
                          IconButton(
                            tooltip: 'Toggle favorite',
                            icon: Icon(
                              m.isFavorite ? Icons.star : Icons.star_border,
                              color: m.isFavorite ? Colors.amber : null,
                              size: 20,
                            ),
                            onPressed: () => widget.onToggleFavorite(m),
                          ),
                        IconButton(
                          tooltip: 'Call ${m.name}',
                          icon: const Icon(Icons.call_outlined,
                              color: AppTheme.primaryTeal, size: 20),
                          onPressed: () => widget.onCall(m.extension, m.name),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Color _availabilityColor(StaffAvailability availability) {
    switch (availability) {
      case StaffAvailability.available:
        return AppTheme.statusAvailable;
      case StaffAvailability.onCall:
      case StaffAvailability.busy:
        return AppTheme.statusBusy;
      case StaffAvailability.offline:
        return AppTheme.statusOffline;
    }
  }
}
