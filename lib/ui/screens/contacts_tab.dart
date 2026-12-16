import 'package:flutter/material.dart';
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
  String _query = '';
  bool _favoritesOnly = false;
  bool _personalContactsEnabled = false;

  @override
  Widget build(BuildContext context) {
    final filtered = widget.staff.where((m) {
      if (_favoritesOnly && !m.isFavorite) return false;
      if (_query.isEmpty) return true;
      final q = _query.toLowerCase();
      return m.name.toLowerCase().contains(q) ||
          m.extension.contains(q) ||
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
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                hintText: 'Search staff, extension, or office...',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Include personal device contacts'),
              subtitle: const Text(
                  'Permission-based, local only — never uploaded to Peer Center HQ or Wazo'),
              value: _personalContactsEnabled,
              onChanged: (val) => setState(() => _personalContactsEnabled = val),
            ),
          ),
          Expanded(
            child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: filtered.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final m = filtered[index];
                final statusColor = _availabilityColor(m.availability);
                return Card(
                  child: ListTile(
                    leading: Stack(
                      children: [
                        CircleAvatar(
                          backgroundColor:
                              AppTheme.primaryBlue.withValues(alpha: 0.14),
                          child: Text(
                            m.name.substring(0, 1),
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppTheme.primaryBlue,
                            ),
                          ),
                        ),
                        Positioned(
                          right: 0,
                          bottom: 0,
                          child: Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: statusColor,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Theme.of(context).cardColor,
                                width: 2,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    title: Text(
                      m.name,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    subtitle: Text(
                      'Ext ${m.extension} · ${m.department} · ${m.officeName}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: 'Toggle favorite',
                          icon: Icon(
                            m.isFavorite ? Icons.star : Icons.star_border,
                            color: m.isFavorite ? Colors.amber : null,
                          ),
                          onPressed: () => widget.onToggleFavorite(m),
                        ),
                        IconButton(
                          tooltip: 'Call extension ${m.extension}',
                          icon: const Icon(Icons.call_outlined,
                              color: AppTheme.primaryTeal),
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
