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
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final items = widget.callController.history.where((item) {
      if (_missedOnly && item.outcome != CallOutcome.missed) return false;
      if (q.isEmpty) return true;
      return item.remoteName.toLowerCase().contains(q) ||
          item.remoteNumber.toLowerCase().contains(q) ||
          (item.lineLabel?.toLowerCase().contains(q) ?? false);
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
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: const InputDecoration(
                isDense: true,
                hintText: 'Search call history by name, number, or line...',
                prefixIcon: Icon(Icons.search),
              ),
            ),
          ),
          Expanded(
            child: items.isEmpty
                ? const Center(child: Text('No matching calls.'))
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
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
                        margin: EdgeInsets.zero,
                        child: ListTile(
                          dense: true,
                          visualDensity: const VisualDensity(vertical: -2),
                          contentPadding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 2),
                          leading: CircleAvatar(
                            radius: 17,
                            backgroundColor: color.withValues(alpha: 0.12),
                            child: Icon(icon, color: color, size: 18),
                          ),
                          title: Text(
                            item.remoteName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w600,
                              color: isMissed ? AppTheme.statusOffline : null,
                            ),
                          ),
                          subtitle: Text(
                            '${item.remoteNumber} · ${DateFormat.MMMd().add_jm().format(item.timestamp)}'
                            '${item.lineLabel != null ? ' · ${item.lineLabel}' : ''}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          trailing: IconButton(
                            tooltip: 'Call back',
                            icon: const Icon(Icons.call_outlined, size: 20),
                            onPressed: () =>
                                widget.onCall(item.remoteNumber, item.remoteName),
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
}
