import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/auth_models.dart';
import '../models/call_models.dart';
import '../models/directory_models.dart';
import '../sip/sip_engine_bridge.dart';
import 'pilot_demo_data.dart';

class CallController extends ChangeNotifier {
  final SipEngineBridge _sip;
  StreamSubscription<SipRegistrationState>? _regSub;
  StreamSubscription<List<ActiveCall>>? _callsSub;
  StreamSubscription<List<BluetoothDeviceItem>>? _btSub;

  SipRegistrationState _regState = SipRegistrationState.unregistered;
  List<ActiveCall> _activeCalls = [];
  List<CallHistoryItem> _history = [];
  List<StaffMember> _directory = [];
  List<BluetoothDeviceItem> _bluetoothDevices = [];
  List<AuthorizedLine> _authorizedLines = [];
  AuthorizedLine? _selectedLine;
  UserPresence _presence = UserPresence.available;
  int _unreadMissedCount = 0;
  AuthSession? _session;
  String? _lastDialedNumber;

  CallController({required SipEngineBridge sipEngine}) : _sip = sipEngine {
    _regSub = _sip.registrationStream.listen((state) {
      _regState = state;
      notifyListeners();
    });
    _callsSub = _sip.callsStream.listen((calls) {
      // Automatically reject incoming calls when Do Not Disturb is active.
      if (_presence == UserPresence.dnd) {
        final ringing = calls.where((c) => c.state == CallState.ringing).toList();
        for (final r in ringing) {
          unawaited(rejectCall(r.callId));
        }
      }
      _activeCalls = calls.map(_enrichWithDirectoryName).toList();
      unawaited(_syncProximity());
      notifyListeners();
    });
    _btSub = _sip.bluetoothDevicesStream.listen((devices) {
      _bluetoothDevices = devices;
      notifyListeners();
    });
  }

  SipRegistrationState get registrationState => _regState;
  List<ActiveCall> get activeCalls => _activeCalls;
  ActiveCall? get primaryCall =>
      _activeCalls.isEmpty ? null : _activeCalls.first;
  List<CallHistoryItem> get history => List.unmodifiable(_history);
  List<StaffMember> get directory => _directory;
  List<BluetoothDeviceItem> get bluetoothDevices =>
      List.unmodifiable(_bluetoothDevices);
  List<AuthorizedLine> get authorizedLines =>
      List.unmodifiable(_authorizedLines);
  AuthorizedLine? get selectedLine => _selectedLine;
  UserPresence get presence => _presence;
  int get unreadMissedCount => _unreadMissedCount;
  String? get lastDialedNumber => _lastDialedNumber;

  static bool isEmergencyNumber(String input) {
    final normalized = input.replaceAll(RegExp(r'[^0-9]'), '');
    return normalized == '911' || normalized == '112' || normalized == '999';
  }

  void updateDirectory(List<StaffMember> staff) {
    _directory = List.unmodifiable(staff);
    if (_activeCalls.isNotEmpty) {
      _activeCalls = _activeCalls.map(_enrichWithDirectoryName).toList();
    }
    notifyListeners();
  }

  String? resolveDisplayName(String numberOrExt) {
    final cleaned = numberOrExt.trim();
    if (cleaned.isEmpty) return null;
    final digits = cleaned.replaceAll(RegExp(r'\D'), '');
    for (final s in _directory) {
      if (s.extension == cleaned) return s.name;
      if (s.directDid != null) {
        final didDigits = s.directDid!.replaceAll(RegExp(r'\D'), '');
        if (didDigits.isNotEmpty && didDigits == digits) return s.name;
      }
    }
    return null;
  }

  ActiveCall _enrichWithDirectoryName(ActiveCall call) {
    if (call.remoteName != call.remoteNumber && call.remoteName.isNotEmpty) {
      return call;
    }
    final resolved = resolveDisplayName(call.remoteNumber);
    if (resolved != null) {
      return call.copyWith(remoteName: resolved);
    }
    return call;
  }

  Future<void> _syncProximity() async {
    final hasEarpieceActive = _activeCalls.any(
      (c) => c.state == CallState.active && c.audioRoute == AudioRoute.earpiece,
    );
    try {
      await _sip.setProximityEnabled(hasEarpieceActive);
    } catch (_) {
      // Ignore in widget tests without platform channel handlers
    }
  }

  Future<void> bindSession(AuthSession? session) async {
    _session = session;
    if (session == null) {
      _history = [];
      _authorizedLines = [];
      _selectedLine = null;
      _unreadMissedCount = 0;
      await _sip.unregister();
      notifyListeners();
      return;
    }

    _authorizedLines = session.user.effectiveAuthorizedLines;
    _selectedLine = _authorizedLines.first;

    if (session.isDemoMode) {
      _history = PilotDemoData.initialCallHistory();
      _unreadMissedCount =
          _history.where((h) => h.outcome == CallOutcome.missed).length;
    } else {
      _history = [];
      _unreadMissedCount = 0;
    }

    await _sip.register(session.wazo, mobility: true);
    _regState = _sip.currentRegistration;
    notifyListeners();
  }

  void setPresence(UserPresence presence) {
    _presence = presence;
    notifyListeners();
  }

  void selectOutboundLine(String lineId) {
    final match = _authorizedLines.where((l) => l.id == lineId);
    if (match.isEmpty) {
      throw ArgumentError('Unauthorized caller ID line: $lineId');
    }
    _selectedLine = match.first;
    notifyListeners();
  }

  Future<void> refreshBluetoothDevices() async {
    try {
      _bluetoothDevices = await _sip.getBluetoothDevices();
      notifyListeners();
    } catch (_) {
      // Ignore if platform channel isn't mounted in unit tests
    }
  }

  Future<ActiveCall> placeBusinessCall(
    String destination, {
    String? displayName,
  }) async {
    final session = _session;
    if (session == null) {
      throw StateError('Not signed in.');
    }
    final cleaned = destination.trim();
    if (cleaned.isEmpty) {
      throw ArgumentError('Destination number or extension is required.');
    }
    if (isEmergencyNumber(cleaned)) {
      throw const EmergencyNumberException();
    }

    final callerId = _selectedLine?.number ?? session.user.businessNumber;
    final resolvedName =
        displayName ?? resolveDisplayName(cleaned) ?? cleaned;

    _lastDialedNumber = cleaned;
    final call = await _sip.placeCall(
      destination: cleaned,
      businessCallerId: callerId,
      displayName: resolvedName,
    );
    _history.insert(
      0,
      CallHistoryItem(
        id: 'cdr-${DateTime.now().microsecondsSinceEpoch}',
        tenantId: session.tenant.id,
        remoteNumber: cleaned,
        remoteName: resolvedName,
        direction: CallDirection.outgoing,
        outcome: CallOutcome.answered,
        timestamp: DateTime.now(),
        duration: Duration.zero,
        lineLabel: _selectedLine?.label ?? callerId,
      ),
    );
    notifyListeners();
    return call;
  }

  Future<void> simulateIncomingCall({
    required String callerNumber,
    required String callerName,
  }) async {
    final session = _session;
    if (session == null) return;
    final resolved = resolveDisplayName(callerNumber) ?? callerName;
    final callId = 'inc-${DateTime.now().microsecondsSinceEpoch}';
    if (_presence == UserPresence.dnd) {
      _history.insert(
        0,
        CallHistoryItem(
          id: 'cdr-${DateTime.now().microsecondsSinceEpoch}',
          tenantId: session.tenant.id,
          remoteNumber: callerNumber,
          remoteName: resolved,
          direction: CallDirection.incoming,
          outcome: CallOutcome.declined,
          timestamp: DateTime.now(),
          duration: Duration.zero,
          lineLabel: session.user.businessNumber,
        ),
      );
      notifyListeners();
      return;
    }
    await _sip.handleIncomingPush(
      callId: callId,
      callerNumber: callerNumber,
      callerName: resolved,
      businessCallerId: _selectedLine?.number ?? session.user.businessNumber,
    );
  }

  Future<void> cancelAnsweredElsewhere(String callId) =>
      _sip.cancelCallAnsweredElsewhere(callId);

  Future<void> answerCall(String callId) => _sip.answerCall(callId);

  Future<void> rejectCall(String callId) async {
    final matches = _activeCalls.where((c) => c.callId == callId);
    final call = matches.isEmpty ? null : matches.first;
    await _sip.rejectCall(callId);
    if (call != null && _session != null) {
      _history.insert(
        0,
        CallHistoryItem(
          id: 'cdr-${DateTime.now().microsecondsSinceEpoch}',
          tenantId: _session!.tenant.id,
          remoteNumber: call.remoteNumber,
          remoteName: call.remoteName,
          direction: call.direction,
          outcome: CallOutcome.declined,
          timestamp: DateTime.now(),
          duration: Duration.zero,
          lineLabel: call.businessCallerId,
        ),
      );
      notifyListeners();
    }
  }

  Future<void> hangupCall(String callId) => _sip.hangupCall(callId);
  Future<void> toggleMute(String callId, bool muted) =>
      _sip.toggleMute(callId, muted);
  Future<void> setHold(String callId, bool held) => _sip.setHold(callId, held);

  Future<void> setAudioRoute(String callId, AudioRoute route,
      {String? deviceId}) async {
    await _sip.setAudioRoute(callId, route, deviceId: deviceId);
    await _syncProximity();
  }

  Future<void> toggleSpeaker(String callId, bool enableSpeaker) =>
      setAudioRoute(
          callId, enableSpeaker ? AudioRoute.speaker : AudioRoute.earpiece);

  Future<void> selectBluetooth(String callId, {String? deviceId}) =>
      setAudioRoute(callId, AudioRoute.bluetooth, deviceId: deviceId);

  Future<void> swapCalls() async {
    if (_activeCalls.length < 2) return;
    final active = _activeCalls.where((c) => c.state == CallState.active).toList();
    final held = _activeCalls.where((c) => c.state == CallState.held).toList();
    if (held.isEmpty) return;
    for (final a in active) {
      await _sip.setHold(a.callId, true);
    }
    await _sip.setHold(held.first.callId, false);
  }

  Future<void> mergeConference(String primaryCallId, String secondaryCallId) =>
      _sip.mergeConference(primaryCallId, secondaryCallId);

  Future<void> sendDtmf(String callId, String digit) =>
      _sip.sendDtmf(callId, digit);
  Future<void> blindTransfer(String callId, String target) =>
      _sip.blindTransfer(callId, target);
  Future<void> attendedTransfer(String primaryCallId, String consultCallId) =>
      _sip.attendedTransfer(primaryCallId, consultCallId);

  Future<void> notifyNetworkChange({required bool hasConnectivity}) async {
    await _sip.handleNetworkChange(hasConnectivity: hasConnectivity);
    _regState = _sip.currentRegistration;
    notifyListeners();
  }

  Future<void> reconnect() async {
    final session = _session;
    if (session == null) return;
    await _sip.register(session.wazo, mobility: true);
    _regState = _sip.currentRegistration;
    notifyListeners();
  }

  void markMissedCallsSeen() {
    _unreadMissedCount = 0;
    notifyListeners();
  }

  @override
  void dispose() {
    _regSub?.cancel();
    _callsSub?.cancel();
    _btSub?.cancel();
    super.dispose();
  }
}

class EmergencyNumberException implements Exception {
  const EmergencyNumberException();
}
