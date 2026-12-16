import 'package:flutter/material.dart';
import '../../core/models/auth_models.dart';
import '../../core/models/call_models.dart';
import '../../core/models/directory_models.dart';
import '../../core/services/call_controller.dart';
import '../../core/theme/app_theme.dart';

class HomeTab extends StatelessWidget {
  final AuthSession session;
  final CallController callController;
  final List<StaffMember> favorites;
  final int unreadVoicemails;
  final VoidCallback onOpenVoicemail;
  final VoidCallback onOpenCalls;
  final VoidCallback onOpenSettings;
  final void Function(String number, String name) onPlaceCall;

  const HomeTab({
    super.key,
    required this.session,
    required this.callController,
    required this.favorites,
    required this.unreadVoicemails,
    required this.onOpenVoicemail,
    required this.onOpenCalls,
    required this.onOpenSettings,
    required this.onPlaceCall,
  });

  @override
  Widget build(BuildContext context) {
    final reg = callController.registrationState;
    final statusInfo = _statusVisual(reg);

    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              session.tenant.name,
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              'Ext ${session.user.extension} · ${session.user.businessNumber}',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Settings & Profile',
            onPressed: onOpenSettings,
            icon: const Icon(Icons.settings_outlined),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Accurate SIP / service availability banner
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: statusInfo.$1,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          statusInfo.$2,
                          style:
                              Theme.of(context).textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          statusInfo.$3,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (session.isDemoMode)
                    Chip(
                      label: const Text('PILOT DEMO'),
                      backgroundColor:
                          AppTheme.primaryTeal.withValues(alpha: 0.14),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          // Quick summary tiles
          Row(
            children: [
              Expanded(
                child: _SummaryCard(
                  icon: Icons.call_missed_rounded,
                  color: AppTheme.primaryBlue,
                  title: 'Missed Calls',
                  count: callController.unreadMissedCount,
                  onTap: onOpenCalls,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _SummaryCard(
                  icon: Icons.voicemail_rounded,
                  color: AppTheme.primaryTeal,
                  title: 'New Voicemails',
                  count: unreadVoicemails,
                  onTap: onOpenVoicemail,
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            'Favorites & Speed Dial',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
          ),
          const SizedBox(height: 10),
          if (favorites.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                    'Star colleagues in Contacts to add one-tap speed dial here.'),
              ),
            )
          else
            Wrap(
              spacing: 10,
              runSpacing: 10,
              children: favorites
                  .map(
                    (f) => SizedBox(
                      width: 165,
                      child: Card(
                        child: InkWell(
                          borderRadius: BorderRadius.circular(18),
                          onTap: () => onPlaceCall(f.extension, f.name),
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    CircleAvatar(
                                      radius: 16,
                                      backgroundColor: AppTheme.primaryBlue
                                          .withValues(alpha: 0.12),
                                      child: Text(
                                        f.name.substring(0, 1),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                          color: AppTheme.primaryBlue,
                                        ),
                                      ),
                                    ),
                                    const Spacer(),
                                    const Icon(Icons.call,
                                        size: 18, color: AppTheme.primaryTeal),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  f.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                                Text(
                                  'Ext ${f.extension}',
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          if (session.isDemoMode) ...[
            const SizedBox(height: 24),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Pilot Reliability Simulator',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Test incoming push-to-wake calls and Wi-Fi/cellular recovery without touching production Wazo or Telnyx.',
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        OutlinedButton.icon(
                          onPressed: () => callController.simulateIncomingCall(
                            callerNumber: '+18145550177',
                            callerName: 'Cambria Donor Helpline',
                          ),
                          icon: const Icon(Icons.ring_volume_outlined),
                          label: const Text('Simulate Incoming Call'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () async {
                            await callController.notifyNetworkChange(
                                hasConnectivity: false);
                            await Future<void>.delayed(
                                const Duration(milliseconds: 500));
                            await callController.notifyNetworkChange(
                                hasConnectivity: true);
                          },
                          icon: const Icon(Icons.wifi_find_outlined),
                          label: const Text('Test Network Handoff'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  (Color, String, String) _statusVisual(SipRegistrationState state) {
    switch (state) {
      case SipRegistrationState.registered:
        return (
          AppTheme.statusAvailable,
          'Connected · Ready for Business Calls',
          'SIP TLS + SRTP active · Outbound Caller ID ${session.user.businessNumber}'
        );
      case SipRegistrationState.registering:
        return (
          AppTheme.statusBusy,
          'Connecting to Wazo...',
          'Establishing encrypted SIP TLS registration'
        );
      case SipRegistrationState.reconnecting:
        return (
          AppTheme.statusBusy,
          'Reconnecting...',
          'Network transition detected; recovering SIP registration'
        );
      case SipRegistrationState.error:
      case SipRegistrationState.unregistered:
        return (
          AppTheme.statusOffline,
          'Telephone Service Unavailable',
          'Not registered — incoming/outgoing VoIP calls are unavailable'
        );
    }
  }
}

class _SummaryCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final int count;
  final VoidCallback onTap;

  const _SummaryCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color),
              const SizedBox(height: 10),
              Text(
                '$count',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
              Text(title, style: Theme.of(context).textTheme.bodySmall),
            ],
          ),
        ),
      ),
    );
  }
}
