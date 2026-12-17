import 'package:flutter/material.dart';
import '../../core/models/auth_models.dart';
import '../../core/services/auth_service.dart';
import '../../core/services/pilot_demo_data.dart';

class SettingsScreen extends StatefulWidget {
  final AuthSession session;
  final AuthService authService;
  final ThemeMode themeMode;
  final ValueChanged<ThemeMode> onThemeChanged;

  const SettingsScreen({
    super.key,
    required this.session,
    required this.authService,
    required this.themeMode,
    required this.onThemeChanged,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late List<RegisteredDevice> _devices;

  @override
  void initState() {
    super.initState();
    _devices = PilotDemoData.demoRegisteredDevices();
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.session.user;
    final tenant = widget.session.tenant;
    final isAdmin = user.role == UserRole.admin;

    return Scaffold(
      appBar: AppBar(title: const Text('Settings & Profile')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person_outline)),
              title: Text(user.name,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                '${user.email}\nExt ${user.extension} · DID ${user.businessNumber}',
              ),
              isThreeLine: true,
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.business_outlined),
                  title: const Text('Organization'),
                  subtitle: Text(
                      '${tenant.name} (${tenant.locations.length} office locations)'),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.palette_outlined),
                  title: const Text('Appearance'),
                  trailing: DropdownButton<ThemeMode>(
                    value: widget.themeMode,
                    underline: const SizedBox.shrink(),
                    onChanged: (v) {
                      if (v != null) widget.onThemeChanged(v);
                    },
                    items: const [
                      DropdownMenuItem(
                          value: ThemeMode.system, child: Text('System')),
                      DropdownMenuItem(
                          value: ThemeMode.light, child: Text('Light')),
                      DropdownMenuItem(
                          value: ThemeMode.dark, child: Text('Dark')),
                    ],
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.sms_outlined),
                  title: const Text('Business Messaging (Telnyx SMS/MMS)'),
                  subtitle: Text(tenant.messagingEnabled
                      ? 'Enabled for your organization'
                      : 'Optional module — disabled by organization admin'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.warning_amber_rounded, color: Colors.amber),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Emergency Calling (E911) Notice',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                    ],
                  ),
                  SizedBox(height: 8),
                  Text(
                    'Mobile VoIP 911 calling is not equivalent to native cellular emergency calling. Dispatchable addresses are tied to registered office locations and require active internet connectivity. Always use your device\'s native cellular dialer for emergencies when available.',
                  ),
                ],
              ),
            ),
          ),
          if (isAdmin) ...[
            const SizedBox(height: 20),
            Text(
              'Organization Administration',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: _devices.map((d) {
                  return ListTile(
                    leading: Icon(
                      d.online ? Icons.phone_android : Icons.phonelink_off,
                      color: d.online ? Colors.green : Colors.grey,
                    ),
                    title: Text('${d.userName} (Ext ${d.extension})'),
                    subtitle: Text(d.platform),
                    trailing: TextButton(
                      onPressed: () {
                        setState(() {
                          _devices.removeWhere((x) => x.deviceId == d.deviceId);
                        });
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                              content: Text(
                                  'Revoked mobile device access for ${d.userName}')),
                        );
                      },
                      child: const Text('Revoke'),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
          const SizedBox(height: 24),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
              minimumSize: const Size(double.infinity, 50),
            ),
            onPressed: () async {
              await widget.authService.signOut();
              if (context.mounted) Navigator.of(context).pop();
            },
            icon: const Icon(Icons.logout),
            label: const Text('Sign Out & Revoke This Device'),
          ),
        ],
      ),
    );
  }
}
