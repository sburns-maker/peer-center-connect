import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../core/models/call_models.dart';
import '../../core/models/directory_models.dart';
import '../../core/services/call_controller.dart';
import '../../core/theme/app_theme.dart';

class ActiveCallScreen extends StatefulWidget {
  final CallController callController;
  final VoidCallback onMinimize;
  final bool isDemoMode;

  const ActiveCallScreen({
    super.key,
    required this.callController,
    required this.onMinimize,
    this.isDemoMode = false,
  });

  @override
  State<ActiveCallScreen> createState() => _ActiveCallScreenState();
}

class _ActiveCallScreenState extends State<ActiveCallScreen> {
  bool _showDtmf = false;
  Timer? _durationTimer;

  @override
  void initState() {
    super.initState();
    widget.callController.refreshBluetoothDevices();
    _durationTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _durationTimer?.cancel();
    super.dispose();
  }

  String _formatDuration(ActiveCall call) {
    final anchor = call.connectedAt ?? call.startedAt;
    if (call.state != CallState.active && call.state != CallState.held) {
      return call.state.name.toUpperCase();
    }
    final elapsed = DateTime.now().difference(anchor);
    final mins = elapsed.inMinutes.toString().padLeft(2, '0');
    final secs = (elapsed.inSeconds % 60).toString().padLeft(2, '0');
    final prefix = call.state == CallState.held ? 'ON HOLD · ' : '';
    return '$prefix$mins:$secs';
  }

  Future<void> _showAddCallDialog(BuildContext context) async {
    final targetController = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Call'),
        content: TextField(
          controller: targetController,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(
            labelText: 'Extension or phone number',
            hintText: 'e.g. 103 or +18145550103',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final target = targetController.text.trim();
              if (target.isEmpty) return;
              Navigator.of(ctx).pop();
              await widget.callController.placeBusinessCall(target);
            },
            child: const Text('Dial'),
          ),
        ],
      ),
    );
  }

  Future<void> _showTransferDialog(
      BuildContext context, ActiveCall call) async {
    final targetController = TextEditingController();
    var attended = false;
    var query = '';
    StaffMember? selectedMember;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final q = query.trim().toLowerCase();
          final matches = widget.callController.directory.where((m) {
            if (q.isEmpty) return true;
            return m.name.toLowerCase().contains(q) ||
                m.extension.toLowerCase().contains(q) ||
                (m.directDid?.toLowerCase().contains(q) ?? false) ||
                m.department.toLowerCase().contains(q) ||
                m.officeName.toLowerCase().contains(q);
          }).toList();

          return AlertDialog(
            title: const Text('Transfer Call'),
            content: SizedBox(
              width: 340,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: targetController,
                    onChanged: (val) => setModalState(() {
                      query = val;
                      if (selectedMember != null &&
                          val.trim() != selectedMember!.extension) {
                        selectedMember = null;
                      }
                    }),
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Search staff or enter ext / number',
                      hintText: 'Name, ext (103), or phone number',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                  if (widget.callController.directory.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    SizedBox(
                      height: 180,
                      child: matches.isEmpty
                          ? const Center(
                              child: Text(
                                'No matching staff — dial number directly.',
                                style: TextStyle(fontSize: 12),
                              ),
                            )
                          : ListView.builder(
                              itemCount: matches.length,
                              itemBuilder: (ctx, i) {
                                final m = matches[i];
                                final isSelected = selectedMember?.id == m.id;
                                final dotColor =
                                    m.availability == StaffAvailability.available
                                        ? AppTheme.statusAvailable
                                        : (m.availability ==
                                                StaffAvailability.offline
                                            ? AppTheme.statusOffline
                                            : AppTheme.statusBusy);
                                return ListTile(
                                  dense: true,
                                  selected: isSelected,
                                  visualDensity:
                                      const VisualDensity(vertical: -2),
                                  contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 8),
                                  leading: Container(
                                    width: 10,
                                    height: 10,
                                    decoration: BoxDecoration(
                                      color: dotColor,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  title: Text(
                                    m.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  subtitle: Text(
                                    'Ext ${m.extension} · ${m.department}'
                                    '${m.directDid != null ? ' · ${m.directDid}' : ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  onTap: () {
                                    setModalState(() {
                                      selectedMember = m;
                                      targetController.text = m.extension;
                                      query = m.extension;
                                    });
                                  },
                                );
                              },
                            ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Attended transfer'),
                    subtitle: const Text(
                        'Speak with recipient before completing transfer'),
                    value: attended,
                    onChanged: (v) => setModalState(() => attended = v),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () async {
                  final target = targetController.text.trim();
                  if (target.isEmpty) return;
                  Navigator.of(ctx).pop();
                  if (attended) {
                    await widget.callController.setHold(call.callId, true);
                    final consult =
                        await widget.callController.placeBusinessCall(
                      target,
                      displayName: selectedMember?.name ?? 'Consult $target',
                    );
                    await widget.callController
                        .attendedTransfer(call.callId, consult.callId);
                  } else {
                    await widget.callController
                        .blindTransfer(call.callId, target);
                  }
                },
                child:
                    Text(attended ? 'Consult & Transfer' : 'Blind Transfer'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _handleBluetoothTap(
      BuildContext context, ActiveCall call) async {
    await widget.callController.refreshBluetoothDevices();
    final devices = widget.callController.bluetoothDevices;

    if (!context.mounted) return;
    if (devices.isEmpty) {
      if (call.audioRoute == AudioRoute.bluetooth) {
        await widget.callController.setAudioRoute(call.callId, AudioRoute.earpiece);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No connected Bluetooth audio devices detected.'),
          ),
        );
      }
      return;
    }

    if (devices.length == 1 && call.audioRoute != AudioRoute.bluetooth) {
      await widget.callController
          .selectBluetooth(call.callId, deviceId: devices.first.id);
      return;
    }

    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Select Audio Output',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            ...devices.map(
              (d) => ListTile(
                leading: const Icon(Icons.bluetooth_audio),
                title: Text(d.name),
                trailing: (call.audioRoute == AudioRoute.bluetooth &&
                        (call.bluetoothDeviceName == d.name || d.isActive))
                    ? const Icon(Icons.check, color: AppTheme.primaryTeal)
                    : null,
                onTap: () async {
                  Navigator.of(ctx).pop();
                  await widget.callController
                      .selectBluetooth(call.callId, deviceId: d.id);
                },
              ),
            ),
            ListTile(
              leading: const Icon(Icons.hearing),
              title: const Text('Phone Earpiece'),
              onTap: () async {
                Navigator.of(ctx).pop();
                await widget.callController
                    .setAudioRoute(call.callId, AudioRoute.earpiece);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final calls = widget.callController.activeCalls;
    if (calls.isEmpty) return const SizedBox.shrink();

    final primary = calls.firstWhere(
      (c) => c.state == CallState.active || c.state == CallState.ringing,
      orElse: () => calls.first,
    );
    final secondaryCalls =
        calls.where((c) => c.callId != primary.callId).toList();

    final speakerOn = primary.audioRoute == AudioRoute.speaker;
    final bluetoothOn = primary.audioRoute == AudioRoute.bluetooth;
    final btDevices = widget.callController.bluetoothDevices;
    final btLabel = bluetoothOn && primary.bluetoothDeviceName != null
        ? primary.bluetoothDeviceName!
        : (btDevices.isNotEmpty ? 'Bluetooth (${btDevices.length})' : 'Bluetooth');

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) widget.onMinimize();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light,
        child: Scaffold(
          backgroundColor: AppTheme.darkBackground,
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
              child: Column(
                children: [
                  // Top bar: Minimize | Business Line Pill | Add Call
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Minimize call',
                        onPressed: widget.onMinimize,
                        icon: const Icon(Icons.keyboard_arrow_down_rounded,
                            color: Colors.white, size: 30),
                      ),
                      Expanded(
                        child: Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: const Color(0xFF1E3A5F),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: const Color(0xFF38BDF8),
                                width: 1.2,
                              ),
                            ),
                            child: Text(
                              '${widget.isDemoMode ? 'DEMO · ' : ''}${primary.businessCallerId}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Add call',
                        onPressed: primary.state == CallState.ringing
                            ? null
                            : () => _showAddCallDialog(context),
                        icon: const Icon(Icons.add_call,
                            color: Colors.white, size: 24),
                      ),
                    ],
                  ),
                  if (secondaryCalls.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: Colors.white10,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Other call: ${secondaryCalls.first.remoteName} (${secondaryCalls.first.state.name.toUpperCase()})',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.tealAccent, fontSize: 12),
                            ),
                          ),
                          TextButton(
                            onPressed: widget.callController.swapCalls,
                            child: const Text('Swap'),
                          ),
                          TextButton(
                            onPressed: () =>
                                widget.callController.mergeConference(
                              primary.callId,
                              secondaryCalls.first.callId,
                            ),
                            child: const Text('Merge'),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const Spacer(),
                  CircleAvatar(
                    radius: 42,
                    backgroundColor: AppTheme.primaryTeal.withValues(alpha: 0.25),
                    child: Text(
                      primary.remoteName.substring(0, 1).toUpperCase(),
                      style: const TextStyle(
                        fontSize: 34,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    primary.remoteName,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                        ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 4),
                  if (primary.remoteName != primary.remoteNumber)
                    Text(
                      primary.remoteNumber,
                      style: const TextStyle(color: Colors.white70),
                    ),
                  const SizedBox(height: 6),
                  Text(
                    _formatDuration(primary),
                    style: const TextStyle(
                      color: Color(0xFF5EEAD4),
                      fontWeight: FontWeight.w600,
                      letterSpacing: 1.0,
                    ),
                  ),
                  const Spacer(),
                  if (primary.state == CallState.ringing) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        FloatingActionButton.large(
                          heroTag: 'reject_call',
                          backgroundColor: AppTheme.statusOffline,
                          foregroundColor: Colors.white,
                          onPressed: () =>
                              widget.callController.rejectCall(primary.callId),
                          child: const Icon(Icons.call_end_rounded),
                        ),
                        FloatingActionButton.large(
                          heroTag: 'answer_call',
                          backgroundColor: AppTheme.statusAvailable,
                          foregroundColor: Colors.white,
                          onPressed: () =>
                              widget.callController.answerCall(primary.callId),
                          child: const Icon(Icons.call_rounded),
                        ),
                      ],
                    ),
                  ] else ...[
                    if (_showDtmf) ...[
                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        alignment: WrapAlignment.center,
                        children: [
                          '1',
                          '2',
                          '3',
                          '4',
                          '5',
                          '6',
                          '7',
                          '8',
                          '9',
                          '*',
                          '0',
                          '#'
                        ]
                            .map(
                              (d) => OutlinedButton(
                                onPressed: () => widget.callController
                                    .sendDtmf(primary.callId, d),
                                child: Text(d,
                                    style:
                                        const TextStyle(color: Colors.white)),
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: () => setState(() => _showDtmf = false),
                        child: const Text('Hide Keypad'),
                      ),
                    ] else
                      // Samsung-style balanced 3x2 control grid
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 340),
                        child: GridView.count(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          crossAxisCount: 3,
                          mainAxisSpacing: 14,
                          crossAxisSpacing: 12,
                          childAspectRatio: 1.05,
                          children: [
                            _CallActionButton(
                              icon: primary.isMuted ? Icons.mic_off : Icons.mic,
                              label: primary.isMuted ? 'Unmute' : 'Mute',
                              active: primary.isMuted,
                              onTap: () => widget.callController.toggleMute(
                                  primary.callId, !primary.isMuted),
                            ),
                            _CallActionButton(
                              icon: Icons.dialpad,
                              label: 'Keypad',
                              active: _showDtmf,
                              onTap: () =>
                                  setState(() => _showDtmf = !_showDtmf),
                            ),
                            _CallActionButton(
                              icon: speakerOn
                                  ? Icons.volume_up
                                  : Icons.volume_down,
                              label: 'Speaker',
                              active: speakerOn,
                              onTap: () => widget.callController
                                  .toggleSpeaker(primary.callId, !speakerOn),
                            ),
                            _CallActionButton(
                              icon: Icons.bluetooth_audio,
                              label: btLabel,
                              active: bluetoothOn,
                              onTap: () =>
                                  _handleBluetoothTap(context, primary),
                            ),
                            _CallActionButton(
                              icon: primary.state == CallState.held
                                  ? Icons.play_arrow
                                  : Icons.pause,
                              label: primary.state == CallState.held
                                  ? 'Resume'
                                  : 'Hold',
                              active: primary.state == CallState.held,
                              onTap: () => widget.callController.setHold(
                                  primary.callId,
                                  primary.state != CallState.held),
                            ),
                            _CallActionButton(
                              icon: Icons.phone_forwarded,
                              label: 'Transfer',
                              active: false,
                              onTap: () =>
                                  _showTransferDialog(context, primary),
                            ),
                          ],
                        ),
                      ),
                    const SizedBox(height: 22),
                    FloatingActionButton.large(
                      heroTag: 'end_call',
                      backgroundColor: AppTheme.statusOffline,
                      foregroundColor: Colors.white,
                      onPressed: () =>
                          widget.callController.hangupCall(primary.callId),
                      child: const Icon(Icons.call_end_rounded),
                    ),
                  ],
                  const SizedBox(height: 8),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _CallActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final VoidCallback onTap;

  const _CallActionButton({
    required this.icon,
    required this.label,
    required this.active,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: onTap,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton.filledTonal(
            style: IconButton.styleFrom(
              minimumSize: const Size(56, 56),
              backgroundColor: active ? AppTheme.primaryTeal : Colors.white12,
              foregroundColor: Colors.white,
            ),
            onPressed: onTap,
            icon: Icon(icon),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
