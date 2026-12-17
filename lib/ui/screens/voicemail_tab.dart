import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../../core/models/auth_models.dart';
import '../../core/models/voicemail_models.dart';
import '../../core/theme/app_theme.dart';

class VoicemailTab extends StatefulWidget {
  final AuthSession session;
  final List<VoicemailMessage> voicemails;
  final void Function(String id) onMarkRead;
  final void Function(String id) onDelete;
  final void Function(String number, String name) onCallback;

  const VoicemailTab({
    super.key,
    required this.session,
    required this.voicemails,
    required this.onMarkRead,
    required this.onDelete,
    required this.onCallback,
  });

  @override
  State<VoicemailTab> createState() => _VoicemailTabState();
}

class _VoicemailTabState extends State<VoicemailTab> {
  static const _audioChannel =
      MethodChannel('com.peercenter.connect/voicemail_audio');
  static const _audioEvents =
      EventChannel('com.peercenter.connect/voicemail_audio_events');

  String? _playingId;
  double _progress = 0.0;
  StreamSubscription<dynamic>? _audioSub;

  @override
  void dispose() {
    _audioSub?.cancel();
    super.dispose();
  }

  void _ensureAudioListener() {
    if (_audioSub != null) return;
    _audioSub = _audioEvents.receiveBroadcastStream().listen(
      (event) {
        if (event is! Map || !mounted) return;
        final type = event['type'] as String?;
        final id = event['id'] as String?;
        if (type == 'progress' && id == _playingId) {
          final pos = (event['positionMs'] as num?)?.toDouble() ?? 0;
          final dur = (event['durationMs'] as num?)?.toDouble() ?? 1;
          setState(() => _progress = (pos / dur).clamp(0.0, 1.0));
        } else if (type == 'completed' || type == 'stopped' || type == 'error') {
          if (id == _playingId) {
            setState(() {
              _playingId = null;
              _progress = 0.0;
            });
          }
        }
      },
      onError: (_) {},
    );
  }

  Future<void> _togglePlayback(VoicemailMessage vm) async {
    final isPlaying = _playingId == vm.id;
    if (isPlaying) {
      setState(() {
        _playingId = null;
        _progress = 0.0;
      });
      try {
        await _audioChannel.invokeMethod('stop');
      } catch (_) {}
      return;
    }

    setState(() {
      _playingId = vm.id;
      _progress = 0.0;
    });
    if (!vm.isRead) widget.onMarkRead(vm.id);

    try {
      await _audioChannel.invokeMethod('play', {
        'id': vm.id,
        'url': vm.audioUrl,
        'isDemo': widget.session.isDemoMode,
        'headers': {
          'X-Auth-Token': widget.session.wazo.wazoAuthToken,
          'Wazo-Tenant': widget.session.tenant.id,
        },
      });
      _ensureAudioListener();
    } catch (_) {
      // Fallback gracefully in non-Android test environments
    }
  }

  Future<void> _confirmDelete(BuildContext context, VoicemailMessage vm) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Voicemail?'),
        content: Text(
          'Delete voicemail from ${vm.callerName} (${vm.callerNumber})? This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      if (_playingId == vm.id) {
        try {
          await _audioChannel.invokeMethod('stop');
        } catch (_) {}
      }
      widget.onDelete(vm.id);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Voicemail'),
        actions: [
          IconButton(
            tooltip: 'Greeting info',
            icon: const Icon(Icons.record_voice_over_outlined),
            onPressed: () {
              showDialog<void>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Voicemail Greetings'),
                  content: const Text(
                    'Voicemail greetings are stored on Wazo. Dial *98 from your extension to record or switch your active greeting.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('Close'),
                    ),
                    FilledButton(
                      onPressed: () {
                        Navigator.of(ctx).pop();
                        widget.onCallback('*98', 'Wazo Voicemail Portal');
                      },
                      child: const Text('Dial *98'),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
      body: widget.voicemails.isEmpty
          ? const Center(child: Text('Voicemail inbox is empty.'))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: widget.voicemails.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final vm = widget.voicemails[index];
                final isPlaying = _playingId == vm.id;
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (!vm.isRead)
                              Container(
                                width: 10,
                                height: 10,
                                margin: const EdgeInsets.only(right: 8),
                                decoration: const BoxDecoration(
                                  color: AppTheme.primaryTeal,
                                  shape: BoxShape.circle,
                                ),
                              ),
                            Expanded(
                              child: Text(
                                vm.callerName,
                                style: TextStyle(
                                  fontWeight: vm.isRead
                                      ? FontWeight.w500
                                      : FontWeight.w700,
                                  fontSize: 16,
                                ),
                              ),
                            ),
                            Text(
                              '${vm.duration.inSeconds}s',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${vm.callerNumber} · ${DateFormat.MMMd().add_jm().format(vm.receivedAt)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        if (isPlaying) ...[
                          const SizedBox(height: 10),
                          LinearProgressIndicator(
                            value: _progress > 0 ? _progress : null,
                          ),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: () => _togglePlayback(vm),
                              icon: Icon(
                                  isPlaying ? Icons.stop : Icons.play_arrow),
                              label: Text(isPlaying ? 'Stop' : 'Play'),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              tooltip: 'Call back',
                              icon: const Icon(Icons.call_outlined),
                              onPressed: () => widget.onCallback(
                                  vm.callerNumber, vm.callerName),
                            ),
                            if (!vm.isRead)
                              IconButton(
                                tooltip: 'Mark as read',
                                icon: const Icon(Icons.mark_email_read_outlined),
                                onPressed: () => widget.onMarkRead(vm.id),
                              ),
                            const Spacer(),
                            IconButton(
                              tooltip: 'Delete voicemail',
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () => _confirmDelete(context, vm),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
