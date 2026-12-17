import 'dart:async';
import 'package:flutter/foundation.dart';
import '../models/auth_models.dart';
import '../models/call_models.dart';
import '../sip/sip_engine_bridge.dart';
import 'pilot_demo_data.dart';

class CallController extends ChangeNotifier {
  final SipEngineBridge _sip;
  StreamSubscription<SipRegistrationState>? _regSub;
  StreamSubscription<List<ActiveCall>>? _callsSub;

  SipRegistrationState _regState = SipRegistrationState.unregistered;
  List<ActiveCall> _activeCalls = [];
  List<CallHistoryItem> _history = [];
  int _unreadMissedCount = 0;
  AuthSession? _session;
  String? _lastDialedNumber;

  CallController({required SipEngineBridge sipEngine}) : _sip = sipEngine {
    _regSub = _sip.registrationStream.listen((state) {
      _regState = state;
      notifyListeners();
    });
    _callsSub = _sip.callsStream.listen((calls) {
      _activeCalls = calls;
      notifyListeners();
    });
  }

  SipRegistrationState get registrationState => _regState;
  List<ActiveCall> get activeCalls => _activeCalls;
  ActiveCall? get primaryCall => _activeCalls.isEmpty ? null : _activeCalls.first;
  List<CallHistoryItem> get history => List.unmodifiable(_history);
  int get unreadMissedCount => _unreadMissedCount;
  String? get lastDialedNumber => _lastDialedNumber;

  static bool isEmergencyNumber(String input) {
    final normalized = input.replaceAll(RegExp(r'[^0-9]'), '');
    return normalized == '911' || normalized == '112' || normalized == '999';
  }

  Future<void> bindSession(AuthSession? session) async {
    _session = session;
    if (session == null) {
      _history = [];
      _unreadMissedCount = 0;
      await _sip.unregister();
      notifyListeners();
      return;
    }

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

    _lastDialedNumber = cleaned;
    final call = await _sip.placeCall(
      destination: cleaned,
      businessCallerId: session.user.businessNumber,
      displayName: displayName ?? cleaned,
    );
    _history.insert(
      0,
      CallHistoryItem(
        id: 'cdr-${DateTime.now().microsecondsSinceEpoch}',
        tenantId: session.tenant.id,
        remoteNumber: cleaned,
        remoteName: displayName ?? cleaned,
        direction: CallDirection.outgoing,
        outcome: CallOutcome.answered,
        timestamp: DateTime.now(),
        duration: Duration.zero,
        lineLabel: session.user.businessNumber,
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
    await _sip.handleIncomingPush(
      callId: 'inc-${DateTime.now().microsecondsSinceEpoch}',
      callerNumber: callerNumber,
      callerName: callerName,
      businessCallerId: session.user.businessNumber,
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
  Future<void> setAudioRoute(String callId, AudioRoute route) =>
      _sip.setAudioRoute(callId, route);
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

  void markMissedCallsSeen() {
    _unreadMissedCount = 0;
    notifyListeners();
  }

  @override
  void dispose() {
    _regSub?.cancel();
    _callsSub?.cancel();
    super.dispose();
  }
}

class EmergencyNumberException implements Exception {
  const EmergencyNumberException();
}
