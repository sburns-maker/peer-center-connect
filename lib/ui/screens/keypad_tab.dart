import 'package:flutter/material.dart';
import '../../core/models/auth_models.dart';
import '../../core/services/call_controller.dart';
import '../../core/theme/app_theme.dart';

class KeypadTab extends StatefulWidget {
  final AuthSession session;
  final CallController callController;
  final Future<void> Function(String number) onDial;

  const KeypadTab({
    super.key,
    required this.session,
    required this.callController,
    required this.onDial,
  });

  @override
  State<KeypadTab> createState() => _KeypadTabState();
}

class _KeypadTabState extends State<KeypadTab> {
  String _digits = '';

  static const _keys = [
    ('1', ''),
    ('2', 'ABC'),
    ('3', 'DEF'),
    ('4', 'GHI'),
    ('5', 'JKL'),
    ('6', 'MNO'),
    ('7', 'PQRS'),
    ('8', 'TUV'),
    ('9', 'WXYZ'),
    ('*', ''),
    ('0', '+'),
    ('#', ''),
  ];

  void _append(String char) => setState(() => _digits += char);

  void _backspace() {
    if (_digits.isEmpty) return;
    setState(() => _digits = _digits.substring(0, _digits.length - 1));
  }

  void _redial() {
    final last = widget.callController.lastDialedNumber;
    if (last != null && last.isNotEmpty) {
      setState(() => _digits = last);
    }
  }

  Future<void> _selectCallerIdLine(BuildContext context) async {
    final lines = widget.callController.authorizedLines;
    if (lines.length <= 1) return;
    final current = widget.callController.selectedLine;
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(
              title: Text('Authorized Outbound Caller ID',
                  style: TextStyle(fontWeight: FontWeight.w700)),
            ),
            ...lines.map(
              (line) => ListTile(
                leading: const Icon(Icons.phone_enabled_outlined),
                title: Text(line.label),
                subtitle: Text('${line.number} · ${line.callerIdName}'),
                trailing: current?.id == line.id
                    ? const Icon(Icons.check, color: AppTheme.primaryTeal)
                    : null,
                onTap: () {
                  widget.callController.selectOutboundLine(line.id);
                  Navigator.of(ctx).pop();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final selectedLine = widget.callController.selectedLine;
    final callerIdDisplay =
        selectedLine?.number ?? widget.session.user.businessNumber;
    final resolvedContact =
        _digits.isEmpty ? null : widget.callController.resolveDisplayName(_digits);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Keypad'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ActionChip(
              avatar: const Icon(Icons.verified_user_outlined, size: 16),
              label: Text('ID: $callerIdDisplay'),
              onPressed: widget.callController.authorizedLines.length > 1
                  ? () => _selectCallerIdLine(context)
                  : null,
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          const Spacer(),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Column(
              children: [
                Text(
                  _digits.isEmpty ? 'Enter number or extension' : _digits,
                  style: _digits.isEmpty
                      ? Theme.of(context).textTheme.titleMedium?.copyWith(
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          )
                      : Theme.of(context).textTheme.headlineMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.5,
                          ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                SizedBox(
                  height: 20,
                  child: resolvedContact != null
                      ? Text(
                          resolvedContact,
                          style: const TextStyle(
                            color: AppTheme.primaryTeal,
                            fontWeight: FontWeight.w600,
                          ),
                        )
                      : null,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 320),
            child: GridView.count(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisCount: 3,
              mainAxisSpacing: 12,
              crossAxisSpacing: 16,
              childAspectRatio: 1.25,
              children: _keys.map((k) {
                return Material(
                  color: Theme.of(context).cardTheme.color,
                  borderRadius: BorderRadius.circular(20),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => _append(k.$1),
                    onLongPress: k.$1 == '0' ? () => _append('+') : null,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          k.$1,
                          style: Theme.of(context)
                              .textTheme
                              .headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                        if (k.$2.isNotEmpty)
                          Text(
                            k.$2,
                            style: Theme.of(context)
                                .textTheme
                                .labelSmall
                                ?.copyWith(letterSpacing: 1.1),
                          ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                tooltip: 'Redial last number',
                onPressed: widget.callController.lastDialedNumber != null
                    ? _redial
                    : null,
                icon: const Icon(Icons.history),
              ),
              const SizedBox(width: 24),
              SizedBox(
                width: 72,
                height: 72,
                child: FloatingActionButton(
                  backgroundColor: AppTheme.primaryTeal,
                  foregroundColor: Colors.white,
                  shape: const CircleBorder(),
                  onPressed:
                      _digits.isEmpty ? null : () => widget.onDial(_digits),
                  child: const Icon(Icons.call_rounded, size: 32),
                ),
              ),
              const SizedBox(width: 24),
              IconButton(
                tooltip: 'Backspace',
                onPressed: _digits.isEmpty ? null : _backspace,
                icon: const Icon(Icons.backspace_outlined),
              ),
            ],
          ),
          const Spacer(),
        ],
      ),
    );
  }
}
