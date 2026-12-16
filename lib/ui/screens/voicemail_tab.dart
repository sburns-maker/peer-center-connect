import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/voicemail_models.dart';
import '../../core/theme/app_theme.dart';

class VoicemailTab extends StatefulWidget {
  final List<VoicemailMessage> voicemails;
  final void Function(String id) onMarkRead;
  final void Function(String id) onDelete;
  final void Function(String number, String name) onCallback;

  const VoicemailTab({
    super.key,
    required this.voicemails,
    required this.onMarkRead,
    required this.onDelete,
    required this.onCallback,
  });

  @override
  State<VoicemailTab> createState() => _VoicemailTabState();
}

class _VoicemailTabState extends State<VoicemailTab> {
  String? _playingId;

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
                    'Voicemail greetings are managed via Wazo (dial *98 from your extension or configure in Peer Center HQ).',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: const Text('OK'),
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
                          const LinearProgressIndicator(),
                        ],
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            FilledButton.tonalIcon(
                              onPressed: () {
                                setState(() {
                                  _playingId = isPlaying ? null : vm.id;
                                });
                                if (!vm.isRead) widget.onMarkRead(vm.id);
                              },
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
