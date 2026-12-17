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
  final ValueChanged<UserPresence> onPresenceChanged;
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
    required this.onPresenceChanged,
    required this.onPlaceCall,
  });

  @override
  Widget build(BuildContext context) {
    final reg = callController.registrationState;
    final statusInfo = _statusVisual(reg);
    final activeLine = callController.selectedLine;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 72,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Peer Center Connect',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
            ),
            Text(
              session.tenant.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
            ),
            Text(
              'Ext ${session.user.extension} · ${activeLine?.number ?? session.user.businessNumber}',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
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
          // Clear connection / demo mode indicator
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Container(
                    width: 12,
                    height: 12,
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
                                    fontWeight: FontWeight.w700,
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
                  if (!session.isDemoMode &&
                      (reg == SipRegistrationState.error ||
                          reg == SipRegistrationState.unregistered))
                    TextButton(
                      onPressed: callController.reconnect,
                      child: const Text('Reconnect'),
                    )
                  else if (session.isDemoMode)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.amber.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: Colors.amber.withValues(alpha: 0.6)),
                      ),
                      child: const Text(
                        'DEMO',
                        style: TextStyle(
                            fontSize: 11, fontWeight: FontWeight.w700),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          // Availability / Presence selector
          SegmentedButton<UserPresence>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(
                value: UserPresence.available,
                label: Text('Available'),
                icon: Icon(Icons.check_circle_outline, size: 16),
              ),
              ButtonSegment(
                value: UserPresence.away,
                label: Text('Away'),
                icon: Icon(Icons.schedule, size: 16),
              ),
              ButtonSegment(
                value: UserPresence.dnd,
                label: Text('DND'),
                icon: Icon(Icons.do_not_disturb_on_outlined, size: 16),
              ),
            ],
            selected: {callController.presence},
            onSelectionChanged: (val) => onPresenceChanged(val.first),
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
          const SizedBox(height: 18),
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
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: favorites.length,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 10,
                mainAxisSpacing: 10,
                mainAxisExtent: 104,
              ),
              itemBuilder: (context, index) {
                final f = favorites[index];
                return Card(
                  margin: EdgeInsets.zero,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => onPlaceCall(f.extension, f.name),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                radius: 15,
                                backgroundColor: AppTheme.primaryBlue
                                    .withValues(alpha: 0.12),
                                child: Text(
                                  f.name.substring(0, 1),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.primaryBlue,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              const Icon(Icons.call,
                                  size: 18, color: AppTheme.primaryTeal),
                            ],
                          ),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                f.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600, fontSize: 14),
                              ),
                              Text(
                                'Ext ${f.extension}',
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          if (session.isDemoMode) ...[
            const SizedBox(height: 20),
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
                      'Simulate incoming calls and Wi-Fi/cellular recovery without touching production Wazo or Telnyx.',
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
    if (session.isDemoMode) {
      return (
        AppTheme.statusBusy,
        'Demo Mode · Simulated Sandbox',
        'MockSipEngine active · Outbound Caller ID ${callController.selectedLine?.number ?? session.user.businessNumber}'
      );
    }
    switch (state) {
      case SipRegistrationState.registered:
        return (
          AppTheme.statusAvailable,
          'Live Service Connected',
          'Wazo SIP TLS + SRTP · Outbound ID ${callController.selectedLine?.number ?? session.user.businessNumber}'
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
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, color: color),
              const SizedBox(height: 8),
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
