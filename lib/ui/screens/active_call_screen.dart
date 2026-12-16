import 'package:flutter/material.dart';
import '../../core/models/call_models.dart';
import '../../core/services/call_controller.dart';
import '../../core/theme/app_theme.dart';

class ActiveCallScreen extends StatefulWidget {
  final CallController callController;

  const ActiveCallScreen({super.key, required this.callController});

  @override
  State<ActiveCallScreen> createState() => _ActiveCallScreenState();
}

class _ActiveCallScreenState extends State<ActiveCallScreen> {
  bool _showDtmf = false;

  Future<void> _showTransferDialog(
      BuildContext context, ActiveCall call) async {
    final targetController = TextEditingController();
    var attended = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: const Text('Transfer Call'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: targetController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Target extension or number',
                  hintText: 'e.g. 103 or +18145550103',
                ),
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Attended transfer'),
                subtitle:
                    const Text('Speak with recipient before completing transfer'),
                value: attended,
                onChanged: (v) => setModalState(() => attended = v),
              ),
            ],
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
                  final consult = await widget.callController
                      .placeBusinessCall(target, displayName: 'Consult $target');
                  await widget.callController
                      .attendedTransfer(call.callId, consult.callId);
                } else {
                  await widget.callController.blindTransfer(call.callId, target);
                }
              },
              child: Text(attended ? 'Consult & Transfer' : 'Blind Transfer'),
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
    final call = calls.first;

    return Scaffold(
      backgroundColor: AppTheme.darkBackground,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            children: [
              Chip(
                backgroundColor: AppTheme.primaryBlue.withValues(alpha: 0.3),
                label: Text(
                  'Business Line: ${call.businessCallerId}',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
              if (calls.length > 1)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    '${calls.length} calls active (call waiting)',
                    style: const TextStyle(color: Colors.tealAccent),
                  ),
                ),
              const Spacer(),
              CircleAvatar(
                radius: 44,
                backgroundColor: AppTheme.primaryTeal.withValues(alpha: 0.2),
                child: Text(
                  call.remoteName.substring(0, 1).toUpperCase(),
                  style: const TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                call.remoteName,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 4),
              Text(
                '${call.remoteNumber} · ${call.state.name.toUpperCase()}',
                style: const TextStyle(color: Colors.white70),
              ),
              const Spacer(),
              if (call.state == CallState.ringing) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    FloatingActionButton.large(
                      heroTag: 'reject_call',
                      backgroundColor: AppTheme.statusOffline,
                      foregroundColor: Colors.white,
                      onPressed: () =>
                          widget.callController.rejectCall(call.callId),
                      child: const Icon(Icons.call_end_rounded),
                    ),
                    FloatingActionButton.large(
                      heroTag: 'answer_call',
                      backgroundColor: AppTheme.statusAvailable,
                      foregroundColor: Colors.white,
                      onPressed: () =>
                          widget.callController.answerCall(call.callId),
                      child: const Icon(Icons.call_rounded),
                    ),
                  ],
                ),
              ] else ...[
                if (_showDtmf)
                  Wrap(
                    spacing: 12,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: ['1', '2', '3', '4', '5', '6', '7', '8', '9', '*', '0', '#']
                        .map(
                          (d) => OutlinedButton(
                            onPressed: () =>
                                widget.callController.sendDtmf(call.callId, d),
                            child: Text(d,
                                style: const TextStyle(color: Colors.white)),
                          ),
                        )
                        .toList(),
                  )
                else
                  Wrap(
                    spacing: 20,
                    runSpacing: 16,
                    alignment: WrapAlignment.center,
                    children: [
                      _CallActionButton(
                        icon: call.isMuted ? Icons.mic_off : Icons.mic,
                        label: call.isMuted ? 'Unmute' : 'Mute',
                        active: call.isMuted,
                        onTap: () => widget.callController
                            .toggleMute(call.callId, !call.isMuted),
                      ),
                      _CallActionButton(
                        icon: Icons.dialpad,
                        label: 'Keypad',
                        active: _showDtmf,
                        onTap: () => setState(() => _showDtmf = !_showDtmf),
                      ),
                      _CallActionButton(
                        icon: _audioIcon(call.audioRoute),
                        label: call.audioRoute.name.toUpperCase(),
                        active: call.audioRoute != AudioRoute.earpiece,
                        onTap: () {
                          final next = AudioRoute.values[
                              (call.audioRoute.index + 1) %
                                  AudioRoute.values.length];
                          widget.callController
                              .setAudioRoute(call.callId, next);
                        },
                      ),
                      _CallActionButton(
                        icon: call.state == CallState.held
                            ? Icons.play_arrow
                            : Icons.pause,
                        label:
                            call.state == CallState.held ? 'Resume' : 'Hold',
                        active: call.state == CallState.held,
                        onTap: () => widget.callController.setHold(
                            call.callId, call.state != CallState.held),
                      ),
                      _CallActionButton(
                        icon: Icons.phone_forwarded,
                        label: 'Transfer',
                        active: false,
                        onTap: () => _showTransferDialog(context, call),
                      ),
                    ],
                  ),
                const SizedBox(height: 28),
                FloatingActionButton.large(
                  heroTag: 'end_call',
                  backgroundColor: AppTheme.statusOffline,
                  foregroundColor: Colors.white,
                  onPressed: () =>
                      widget.callController.hangupCall(call.callId),
                  child: const Icon(Icons.call_end_rounded),
                ),
              ],
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    );
  }

  IconData _audioIcon(AudioRoute route) {
    switch (route) {
      case AudioRoute.earpiece:
        return Icons.hearing;
      case AudioRoute.speaker:
        return Icons.volume_up;
      case AudioRoute.bluetooth:
        return Icons.bluetooth_audio;
    }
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
    return SizedBox(
      width: 82,
      child: Column(
        children: [
          IconButton.filledTonal(
            style: IconButton.styleFrom(
              minimumSize: const Size(56, 56),
              backgroundColor:
                  active ? AppTheme.primaryTeal : Colors.white12,
              foregroundColor: Colors.white,
            ),
            onPressed: onTap,
            icon: Icon(icon),
          ),
          const SizedBox(height: 6),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 12),
          ),
        ],
      ),
    );
  }
}
