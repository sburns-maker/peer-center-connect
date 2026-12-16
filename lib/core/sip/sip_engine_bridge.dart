import 'dart:async';
import 'package:flutter/services.dart';
import '../models/auth_models.dart';
import '../models/call_models.dart';

abstract class SipEngineBridge {
  Stream<SipRegistrationState> get registrationStream;
  Stream<List<ActiveCall>> get callsStream;
  SipRegistrationState get currentRegistration;
  List<ActiveCall> get currentCalls;

  Future<void> register(WazoProvisioningConfig config, {bool mobility = true});
  Future<void> unregister();
  Future<void> handleNetworkChange({required bool hasConnectivity});

  Future<ActiveCall> placeCall({
    required String destination,
    required String businessCallerId,
    String? displayName,
  });

  Future<void> answerCall(String callId);
  Future<void> rejectCall(String callId);
  Future<void> hangupCall(String callId);
  Future<void> toggleMute(String callId, bool muted);
  Future<void> setHold(String callId, bool held);
  Future<void> setAudioRoute(String callId, AudioRoute route);
  Future<void> sendDtmf(String callId, String digit);
  Future<void> blindTransfer(String callId, String target);
  Future<void> attendedTransfer(String primaryCallId, String consultCallId);

  /// Handles push-to-wake incoming call metadata before SIP INVITE arrives.
  Future<void> handleIncomingPush({
    required String callId,
    required String callerNumber,
    required String callerName,
    required String businessCallerId,
  });

  /// Cancels ringing cleanly if answered on a desk phone (e.g. Yealink).
  Future<void> cancelCallAnsweredElsewhere(String callId);

  void dispose();
}

/// Production bridge to native Baresip + CallKit (iOS) / Telecom (Android).
class MethodChannelSipEngine implements SipEngineBridge {
  static const _methodChannel = MethodChannel('com.peercenter.connect/sip');
  static const _eventChannel = EventChannel('com.peercenter.connect/sip_events');

  final _regController = StreamController<SipRegistrationState>.broadcast();
  final _callsController = StreamController<List<ActiveCall>>.broadcast();
  SipRegistrationState _regState = SipRegistrationState.unregistered;
  final List<ActiveCall> _calls = [];
  StreamSubscription<dynamic>? _eventSub;

  MethodChannelSipEngine() {
    _eventSub = _eventChannel.receiveBroadcastStream().listen(_onNativeEvent);
  }

  void _onNativeEvent(dynamic event) {
    if (event is! Map) return;
    final type = event['type'] as String?;
    if (type == 'registration') {
      final stateName = event['state'] as String? ?? 'unregistered';
      _regState = SipRegistrationState.values.firstWhere(
        (e) => e.name == stateName,
        orElse: () => SipRegistrationState.error,
      );
      _regController.add(_regState);
    }
  }

  @override
  Stream<SipRegistrationState> get registrationStream => _regController.stream;

  @override
  Stream<List<ActiveCall>> get callsStream => _callsController.stream;

  @override
  SipRegistrationState get currentRegistration => _regState;

  @override
  List<ActiveCall> get currentCalls => List.unmodifiable(_calls);

  @override
  Future<void> register(WazoProvisioningConfig config,
      {bool mobility = true}) async {
    _regState = SipRegistrationState.registering;
    _regController.add(_regState);
    await _methodChannel.invokeMethod('register', {
      'sipDomain': config.sipDomain,
      'sipPort': config.sipPort,
      'sipTransport': config.sipTransport,
      'sipUsername': config.sipUsername,
      'sipPassword': config.sipPassword,
      'mobility': mobility,
    });
  }

  @override
  Future<void> unregister() async {
    await _methodChannel.invokeMethod('unregister');
    _regState = SipRegistrationState.unregistered;
    _regController.add(_regState);
  }

  @override
  Future<void> handleNetworkChange({required bool hasConnectivity}) async {
    await _methodChannel.invokeMethod('networkChanged', {
      'hasConnectivity': hasConnectivity,
    });
  }

  @override
  Future<ActiveCall> placeCall({
    required String destination,
    required String businessCallerId,
    String? displayName,
  }) async {
    final callId = await _methodChannel.invokeMethod<String>('placeCall', {
          'destination': destination,
          'businessCallerId': businessCallerId,
          'displayName': displayName ?? destination,
        }) ??
        'call-${DateTime.now().millisecondsSinceEpoch}';
    final call = ActiveCall(
      callId: callId,
      remoteNumber: destination,
      remoteName: displayName ?? destination,
      businessCallerId: businessCallerId,
      direction: CallDirection.outgoing,
      state: CallState.dialing,
      startedAt: DateTime.now(),
    );
    _calls.add(call);
    _callsController.add(List.unmodifiable(_calls));
    return call;
  }

  @override
  Future<void> answerCall(String callId) =>
      _methodChannel.invokeMethod('answerCall', {'callId': callId});

  @override
  Future<void> rejectCall(String callId) =>
      _methodChannel.invokeMethod('rejectCall', {'callId': callId});

  @override
  Future<void> hangupCall(String callId) =>
      _methodChannel.invokeMethod('hangupCall', {'callId': callId});

  @override
  Future<void> toggleMute(String callId, bool muted) =>
      _methodChannel.invokeMethod('toggleMute', {'callId': callId, 'muted': muted});

  @override
  Future<void> setHold(String callId, bool held) =>
      _methodChannel.invokeMethod('setHold', {'callId': callId, 'held': held});

  @override
  Future<void> setAudioRoute(String callId, AudioRoute route) =>
      _methodChannel.invokeMethod(
          'setAudioRoute', {'callId': callId, 'route': route.name});

  @override
  Future<void> sendDtmf(String callId, String digit) =>
      _methodChannel.invokeMethod('sendDtmf', {'callId': callId, 'digit': digit});

  @override
  Future<void> blindTransfer(String callId, String target) =>
      _methodChannel.invokeMethod(
          'blindTransfer', {'callId': callId, 'target': target});

  @override
  Future<void> attendedTransfer(String primaryCallId, String consultCallId) =>
      _methodChannel.invokeMethod('attendedTransfer', {
        'primaryCallId': primaryCallId,
        'consultCallId': consultCallId,
      });

  @override
  Future<void> handleIncomingPush({
    required String callId,
    required String callerNumber,
    required String callerName,
    required String businessCallerId,
  }) async {
    await _methodChannel.invokeMethod('handleIncomingPush', {
      'callId': callId,
      'callerNumber': callerNumber,
      'callerName': callerName,
      'businessCallerId': businessCallerId,
    });
  }

  @override
  Future<void> cancelCallAnsweredElsewhere(String callId) async {
    await _methodChannel
        .invokeMethod('cancelCallAnsweredElsewhere', {'callId': callId});
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    _regController.close();
    _callsController.close();
  }
}

/// Deterministic SIP engine for unit/widget/integration tests and Pilot Demo mode.
class MockSipEngine implements SipEngineBridge {
  final _regController = StreamController<SipRegistrationState>.broadcast();
  final _callsController = StreamController<List<ActiveCall>>.broadcast();

  SipRegistrationState _regState = SipRegistrationState.unregistered;
  final List<ActiveCall> _calls = [];
  final List<String> sentDtmfLog = [];
  WazoProvisioningConfig? _lastConfig;
  int _counter = 0;

  @override
  Stream<SipRegistrationState> get registrationStream => _regController.stream;

  @override
  Stream<List<ActiveCall>> get callsStream => _callsController.stream;

  @override
  SipRegistrationState get currentRegistration => _regState;

  @override
  List<ActiveCall> get currentCalls => List.unmodifiable(_calls);

  void _emitCalls() => _callsController.add(List.unmodifiable(_calls));

  @override
  Future<void> register(WazoProvisioningConfig config,
      {bool mobility = true}) async {
    _lastConfig = config;
    _regState = SipRegistrationState.registering;
    _regController.add(_regState);
    await Future<void>.delayed(const Duration(milliseconds: 20));
    _regState = SipRegistrationState.registered;
    _regController.add(_regState);
  }

  @override
  Future<void> unregister() async {
    _calls.clear();
    _emitCalls();
    _regState = SipRegistrationState.unregistered;
    _regController.add(_regState);
  }

  @override
  Future<void> handleNetworkChange({required bool hasConnectivity}) async {
    if (!hasConnectivity) {
      _regState = SipRegistrationState.reconnecting;
      _regController.add(_regState);
      return;
    }
    if (_lastConfig != null) {
      await register(_lastConfig!, mobility: true);
    }
  }

  @override
  Future<ActiveCall> placeCall({
    required String destination,
    required String businessCallerId,
    String? displayName,
  }) async {
    if (_regState != SipRegistrationState.registered) {
      throw StateError('Cannot place call while SIP is $_regState');
    }
    // Automatically place any existing active call on hold (multi-call handling).
    for (var i = 0; i < _calls.length; i++) {
      if (_calls[i].state == CallState.active) {
        _calls[i] = _calls[i].copyWith(state: CallState.held);
      }
    }
    _counter++;
    final call = ActiveCall(
      callId: 'mock-call-$_counter',
      remoteNumber: destination,
      remoteName: displayName ?? destination,
      businessCallerId: businessCallerId,
      direction: CallDirection.outgoing,
      state: CallState.active,
      startedAt: DateTime.now(),
    );
    _calls.add(call);
    _emitCalls();
    return call;
  }

  @override
  Future<void> handleIncomingPush({
    required String callId,
    required String callerNumber,
    required String callerName,
    required String businessCallerId,
  }) async {
    // Prevent duplicate ringing for the same callId.
    if (_calls.any((c) => c.callId == callId)) return;
    _calls.add(ActiveCall(
      callId: callId,
      remoteNumber: callerNumber,
      remoteName: callerName,
      businessCallerId: businessCallerId,
      direction: CallDirection.incoming,
      state: CallState.ringing,
      startedAt: DateTime.now(),
    ));
    _emitCalls();
  }

  @override
  Future<void> cancelCallAnsweredElsewhere(String callId) async {
    _calls.removeWhere((c) => c.callId == callId && c.state == CallState.ringing);
    _emitCalls();
  }

  @override
  Future<void> answerCall(String callId) async {
    for (var i = 0; i < _calls.length; i++) {
      if (_calls[i].callId == callId) {
        _calls[i] = _calls[i].copyWith(state: CallState.active);
      } else if (_calls[i].state == CallState.active) {
        _calls[i] = _calls[i].copyWith(state: CallState.held);
      }
    }
    _emitCalls();
  }

  @override
  Future<void> rejectCall(String callId) async {
    _calls.removeWhere((c) => c.callId == callId);
    _emitCalls();
  }

  @override
  Future<void> hangupCall(String callId) async {
    _calls.removeWhere((c) => c.callId == callId);
    _emitCalls();
  }

  @override
  Future<void> toggleMute(String callId, bool muted) async {
    for (var i = 0; i < _calls.length; i++) {
      if (_calls[i].callId == callId) {
        _calls[i] = _calls[i].copyWith(isMuted: muted);
      }
    }
    _emitCalls();
  }

  @override
  Future<void> setHold(String callId, bool held) async {
    for (var i = 0; i < _calls.length; i++) {
      if (_calls[i].callId == callId) {
        _calls[i] =
            _calls[i].copyWith(state: held ? CallState.held : CallState.active);
      }
    }
    _emitCalls();
  }

  @override
  Future<void> setAudioRoute(String callId, AudioRoute route) async {
    for (var i = 0; i < _calls.length; i++) {
      if (_calls[i].callId == callId) {
        _calls[i] = _calls[i].copyWith(audioRoute: route);
      }
    }
    _emitCalls();
  }

  @override
  Future<void> sendDtmf(String callId, String digit) async {
    sentDtmfLog.add('$callId:$digit');
  }

  @override
  Future<void> blindTransfer(String callId, String target) async {
    _calls.removeWhere((c) => c.callId == callId);
    _emitCalls();
  }

  @override
  Future<void> attendedTransfer(String primaryCallId, String consultCallId) async {
    _calls.removeWhere(
        (c) => c.callId == primaryCallId || c.callId == consultCallId);
    _emitCalls();
  }

  @override
  void dispose() {
    _regController.close();
    _callsController.close();
  }
}
