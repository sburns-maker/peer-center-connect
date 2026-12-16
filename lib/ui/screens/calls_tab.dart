import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/models/call_models.dart';
import '../../core/services/call_controller.dart';
import '../../core/theme/app_theme.dart';

class CallsTab extends StatefulWidget {
  final CallController callController;
  final void Function(String number, String name) onCall;

  const CallsTab({
    super.key,
    required this.callController,
    required this.onCall,
  });

  @override
  State<CallsTab> createState() => _CallsTabState();
}

class _CallsTabState extends State<CallsTab> {
  bool _missedOnly = false;

  @override
  Widget build(BuildContext context) {
    final items = widget.callController.history.where((item) {
      if (_missedOnly) return item.outcome == CallOutcome.missed;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Calls'),
        actions: [
          FilterChip(
            label: const Text('Missed'),
            selected: _missedOnly,
            onSelected: (val) {
              setState(() => _missedOnly = val);
              widget.callController.markMissedCallsSeen();
            },
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: items.isEmpty
          ? const Center(child: Text('No call history yet.'))
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final item = items[index];
                final isMissed = item.outcome == CallOutcome.missed;
                final icon = item.direction == CallDirection.incoming
                    ? (isMissed
                        ? Icons.call_missed_rounded
                        : Icons.call_received_rounded)
                    : Icons.call_made_rounded;
                final color = isMissed
                    ? AppTheme.statusOffline
                    : (item.direction == CallDirection.incoming
                        ? AppTheme.primaryTeal
                        : AppTheme.primaryBlue);

                return Card(
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: color.withValues(alpha: 0.12),
                      child: Icon(icon, color: color),
                    ),
                    title: Text(
                      item.remoteName,
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        color: isMissed ? AppTheme.statusOffline : null,
                      ),
                    ),
                    subtitle: Text(
                      '${item.remoteNumber} · ${DateFormat.MMMd().add_jm().format(item.timestamp)}'
                      '${item.lineLabel != null ? ' · ${item.lineLabel}' : ''}',
                    ),
                    trailing: IconButton(
                      tooltip: 'Call back',
                      icon: const Icon(Icons.call_outlined),
                      onPressed: () =>
                          widget.onCall(item.remoteNumber, item.remoteName),
                    ),
                  ),
                );
              },
            ),
    );
  }
}
