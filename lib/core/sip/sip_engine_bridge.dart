import 'dart:async';
import 'package:flutter/services.dart';
import '../models/auth_models.dart';
import '../models/call_models.dart';

abstract class SipEngineBridge {
  Stream<SipRegistrationState> get registrationStream;
  Stream<List<ActiveCall>> get callsStream;
  Stream<List<BluetoothDeviceItem>> get bluetoothDevicesStream;
  SipRegistrationState get currentRegistration;
  List<ActiveCall> get currentCalls;
  List<BluetoothDeviceItem> get currentBluetoothDevices;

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
  Future<void> setAudioRoute(String callId, AudioRoute route,
      {String? deviceId});
  Future<List<BluetoothDeviceItem>> getBluetoothDevices();
  Future<void> setProximityEnabled(bool enabled);
  Future<void> sendDtmf(String callId, String digit);
  Future<void> blindTransfer(String callId, String target);
  Future<void> attendedTransfer(String primaryCallId, String consultCallId);
  Future<void> mergeConference(String primaryCallId, String secondaryCallId);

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
  static const methodChannelName = 'com.peercenter.connect/sip';
  static const eventChannelName = 'com.peercenter.connect/sip_events';

  final MethodChannel _methodChannel;
  final EventChannel _eventChannel;

  final _regController = StreamController<SipRegistrationState>.broadcast();
  final _callsController = StreamController<List<ActiveCall>>.broadcast();
  final _btController = StreamController<List<BluetoothDeviceItem>>.broadcast();
  final _fcmTokenController = StreamController<String>.broadcast();
  final _deviceRevokedController = StreamController<void>.broadcast();

  SipRegistrationState _regState = SipRegistrationState.unregistered;
  final List<ActiveCall> _calls = [];
  List<BluetoothDeviceItem> _btDevices = [];
  String _activeBusinessCallerId = '';
  StreamSubscription<dynamic>? _eventSub;

  MethodChannelSipEngine({
    MethodChannel? methodChannel,
    EventChannel? eventChannel,
  })  : _methodChannel = methodChannel ?? const MethodChannel(methodChannelName),
        _eventChannel = eventChannel ?? const EventChannel(eventChannelName) {
    _eventSub = _eventChannel.receiveBroadcastStream().listen(
          _onNativeEvent,
          onError: (_) {
            _regState = SipRegistrationState.error;
            _regController.add(_regState);
          },
        );
  }

  Stream<String> get fcmTokenStream => _fcmTokenController.stream;
  Stream<void> get deviceRevokedStream => _deviceRevokedController.stream;

  Future<String?> getEngineInfo() =>
      _methodChannel.invokeMethod<String>('getEngineInfo');

  Future<Map<String, dynamic>> initFcm() async {
    final res = await _methodChannel.invokeMapMethod<String, dynamic>('initFcm');
    return res ?? const {};
  }

  Future<String?> fetchFcmToken() =>
      _methodChannel.invokeMethod<String>('getFcmToken');

  Future<void> deleteFcmToken() =>
      _methodChannel.invokeMethod<void>('deleteFcmToken');

  Future<bool> consumePendingRevocation() async =>
      (await _methodChannel.invokeMethod<bool>('consumePendingRevocation')) ??
      false;

  void _emitCalls() => _callsController.add(List.unmodifiable(_calls));

  void _onNativeEvent(dynamic event) {
    if (event is! Map) return;
    final type = event['type'] as String?;
    final callId = event['callId'] as String? ?? '';
    final remoteUri = event['remoteUri'] as String? ?? '';
    final displayName = event['displayName'] as String? ?? '';

    switch (type) {
      case 'registration':
        final stateName = event['state'] as String? ?? 'unregistered';
        _regState = SipRegistrationState.values.firstWhere(
          (e) => e.name == stateName,
          orElse: () => SipRegistrationState.error,
        );
        _regController.add(_regState);
        break;

      case 'call_incoming':
        if (_calls.any((c) => c.callId == callId)) return;
        _calls.add(ActiveCall(
          callId: callId,
          remoteNumber: remoteUri.isEmpty ? 'Unknown' : remoteUri,
          remoteName: displayName.isEmpty ? remoteUri : displayName,
          businessCallerId: _activeBusinessCallerId,
          direction: CallDirection.incoming,
          state: CallState.ringing,
          startedAt: DateTime.now(),
        ));
        _emitCalls();
        break;

      case 'call_outgoing':
      case 'call_ringing':
      case 'call_progress':
        _updateCallState(callId, CallState.connecting);
        break;

      case 'call_answered':
      case 'call_established':
        _updateCallState(callId, CallState.active);
        break;

      case 'call_held':
        _updateCallState(callId, CallState.held);
        break;

      case 'call_resumed':
        _updateCallState(callId, CallState.active);
        break;

      case 'call_muted':
        final muted = event['muted'] as bool? ?? false;
        for (var i = 0; i < _calls.length; i++) {
          if (_calls[i].callId == callId) {
            _calls[i] = _calls[i].copyWith(isMuted: muted);
          }
        }
        _emitCalls();
        break;

      case 'audio_route_changed':
        final routeName = event['route'] as String? ?? 'earpiece';
        final deviceName = event['deviceName'] as String?;
        final route = AudioRoute.values.firstWhere(
          (r) => r.name == routeName,
          orElse: () => AudioRoute.earpiece,
        );
        for (var i = 0; i < _calls.length; i++) {
          _calls[i] = _calls[i].copyWith(
            audioRoute: route,
            bluetoothDeviceName: deviceName,
          );
        }
        _emitCalls();
        break;

      case 'bluetooth_devices_changed':
        final rawList = event['devices'] as List<dynamic>? ?? [];
        _btDevices = rawList
            .whereType<Map<dynamic, dynamic>>()
            .map(BluetoothDeviceItem.fromMap)
            .toList();
        _btController.add(List.unmodifiable(_btDevices));
        break;

      case 'call_closed':
        _calls.removeWhere((c) => c.callId == callId);
        _emitCalls();
        break;

      case 'fcm_token':
        final detail = event['detail'] as String? ?? '';
        if (detail.isNotEmpty) _fcmTokenController.add(detail);
        break;

      case 'device_revoked':
        _deviceRevokedController.add(null);
        break;
    }
  }

  void _updateCallState(String callId, CallState state) {
    var updated = false;
    for (var i = 0; i < _calls.length; i++) {
      if (_calls[i].callId == callId) {
        final nowActive = state == CallState.active && _calls[i].connectedAt == null;
        _calls[i] = _calls[i].copyWith(
          state: state,
          connectedAt: nowActive ? DateTime.now() : null,
        );
        updated = true;
      } else if (state == CallState.active && _calls[i].state == CallState.active) {
        _calls[i] = _calls[i].copyWith(state: CallState.held);
      }
    }
    if (updated) _emitCalls();
  }

  @override
  Stream<SipRegistrationState> get registrationStream => _regController.stream;

  @override
  Stream<List<ActiveCall>> get callsStream => _callsController.stream;

  @override
  Stream<List<BluetoothDeviceItem>> get bluetoothDevicesStream =>
      _btController.stream;

  @override
  SipRegistrationState get currentRegistration => _regState;

  @override
  List<ActiveCall> get currentCalls => List.unmodifiable(_calls);

  @override
  List<BluetoothDeviceItem> get currentBluetoothDevices =>
      List.unmodifiable(_btDevices);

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
      'displayName': config.sipUsername,
      'mobility': mobility,
    });
  }

  @override
  Future<void> unregister() async {
    await _methodChannel.invokeMethod('unregister');
    _calls.clear();
    _emitCalls();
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
    _activeBusinessCallerId = businessCallerId;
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
    _emitCalls();
    return call;
  }

  @override
  Future<void> answerCall(String callId) =>
      _methodChannel.invokeMethod('answerCall', {'callId': callId});

  @override
  Future<void> rejectCall(String callId) async {
    await _methodChannel.invokeMethod('rejectCall', {'callId': callId});
    _calls.removeWhere((c) => c.callId == callId);
    _emitCalls();
  }

  @override
  Future<void> hangupCall(String callId) async {
    await _methodChannel.invokeMethod('hangupCall', {'callId': callId});
    _calls.removeWhere((c) => c.callId == callId);
    _emitCalls();
  }

  @override
  Future<void> toggleMute(String callId, bool muted) =>
      _methodChannel.invokeMethod('toggleMute', {'callId': callId, 'muted': muted});

  @override
  Future<void> setHold(String callId, bool held) =>
      _methodChannel.invokeMethod('setHold', {'callId': callId, 'held': held});

  @override
  Future<void> setAudioRoute(String callId, AudioRoute route,
          {String? deviceId}) =>
      _methodChannel.invokeMethod('setAudioRoute', {
        'callId': callId,
        'route': route.name,
        if (deviceId != null) 'deviceId': deviceId,
      });

  @override
  Future<List<BluetoothDeviceItem>> getBluetoothDevices() async {
    final raw =
        await _methodChannel.invokeMethod<List<dynamic>>('getBluetoothDevices') ??
            [];
    _btDevices = raw
        .whereType<Map<dynamic, dynamic>>()
        .map(BluetoothDeviceItem.fromMap)
        .toList();
    _btController.add(List.unmodifiable(_btDevices));
    return _btDevices;
  }

  @override
  Future<void> setProximityEnabled(bool enabled) =>
      _methodChannel.invokeMethod('setProximityEnabled', {'enabled': enabled});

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
  Future<void> mergeConference(String primaryCallId, String secondaryCallId) =>
      _methodChannel.invokeMethod('mergeConference', {
        'primaryCallId': primaryCallId,
        'secondaryCallId': secondaryCallId,
      });

  @override
  Future<void> handleIncomingPush({
    required String callId,
    required String callerNumber,
    required String callerName,
    required String businessCallerId,
  }) async {
    _activeBusinessCallerId = businessCallerId;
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
    _calls.removeWhere((c) => c.callId == callId && c.state == CallState.ringing);
    _emitCalls();
  }

  @override
  void dispose() {
    _eventSub?.cancel();
    _regController.close();
    _callsController.close();
    _btController.close();
    _fcmTokenController.close();
    _deviceRevokedController.close();
  }
}

/// Routes live Peer Center HQ / Wazo sessions to the native Baresip engine
/// (`MethodChannelSipEngine`) while keeping `MockSipEngine` strictly for
/// Pilot Demo mode and automated tests.
class SessionRoutingSipEngine implements SipEngineBridge {
  final SipEngineBridge nativeEngine;
  final SipEngineBridge demoEngine;
  bool _useDemo = false;

  final _regController = StreamController<SipRegistrationState>.broadcast();
  final _callsController = StreamController<List<ActiveCall>>.broadcast();
  final _btController = StreamController<List<BluetoothDeviceItem>>.broadcast();
  late final StreamSubscription<SipRegistrationState> _nativeRegSub;
  late final StreamSubscription<SipRegistrationState> _demoRegSub;
  late final StreamSubscription<List<ActiveCall>> _nativeCallsSub;
  late final StreamSubscription<List<ActiveCall>> _demoCallsSub;
  late final StreamSubscription<List<BluetoothDeviceItem>> _nativeBtSub;
  late final StreamSubscription<List<BluetoothDeviceItem>> _demoBtSub;

  SessionRoutingSipEngine({
    SipEngineBridge? nativeEngine,
    SipEngineBridge? demoEngine,
  })  : nativeEngine = nativeEngine ?? MethodChannelSipEngine(),
        demoEngine = demoEngine ?? MockSipEngine() {
    _nativeRegSub = this.nativeEngine.registrationStream.listen((state) {
      if (!_useDemo) _regController.add(state);
    });
    _demoRegSub = this.demoEngine.registrationStream.listen((state) {
      if (_useDemo) _regController.add(state);
    });
    _nativeCallsSub = this.nativeEngine.callsStream.listen((calls) {
      if (!_useDemo) _callsController.add(calls);
    });
    _demoCallsSub = this.demoEngine.callsStream.listen((calls) {
      if (_useDemo) _callsController.add(calls);
    });
    _nativeBtSub = this.nativeEngine.bluetoothDevicesStream.listen((devices) {
      if (!_useDemo) _btController.add(devices);
    });
    _demoBtSub = this.demoEngine.bluetoothDevicesStream.listen((devices) {
      if (_useDemo) _btController.add(devices);
    });
  }

  bool get isDemoActive => _useDemo;
  SipEngineBridge get activeEngine => _useDemo ? demoEngine : nativeEngine;

  void setDemoMode(bool isDemo) {
    _useDemo = isDemo;
    _regController.add(activeEngine.currentRegistration);
    _callsController.add(activeEngine.currentCalls);
    _btController.add(activeEngine.currentBluetoothDevices);
  }

  @override
  Stream<SipRegistrationState> get registrationStream => _regController.stream;

  @override
  Stream<List<ActiveCall>> get callsStream => _callsController.stream;

  @override
  Stream<List<BluetoothDeviceItem>> get bluetoothDevicesStream =>
      _btController.stream;

  @override
  SipRegistrationState get currentRegistration =>
      activeEngine.currentRegistration;

  @override
  List<ActiveCall> get currentCalls => activeEngine.currentCalls;

  @override
  List<BluetoothDeviceItem> get currentBluetoothDevices =>
      activeEngine.currentBluetoothDevices;

  @override
  Future<void> register(WazoProvisioningConfig config, {bool mobility = true}) =>
      activeEngine.register(config, mobility: mobility);

  @override
  Future<void> unregister() => activeEngine.unregister();

  @override
  Future<void> handleNetworkChange({required bool hasConnectivity}) =>
      activeEngine.handleNetworkChange(hasConnectivity: hasConnectivity);

  @override
  Future<ActiveCall> placeCall({
    required String destination,
    required String businessCallerId,
    String? displayName,
  }) =>
      activeEngine.placeCall(
        destination: destination,
        businessCallerId: businessCallerId,
        displayName: displayName,
      );

  @override
  Future<void> answerCall(String callId) => activeEngine.answerCall(callId);

  @override
  Future<void> rejectCall(String callId) => activeEngine.rejectCall(callId);

  @override
  Future<void> hangupCall(String callId) => activeEngine.hangupCall(callId);

  @override
  Future<void> toggleMute(String callId, bool muted) =>
      activeEngine.toggleMute(callId, muted);

  @override
  Future<void> setHold(String callId, bool held) =>
      activeEngine.setHold(callId, held);

  @override
  Future<void> setAudioRoute(String callId, AudioRoute route,
          {String? deviceId}) =>
      activeEngine.setAudioRoute(callId, route, deviceId: deviceId);

  @override
  Future<List<BluetoothDeviceItem>> getBluetoothDevices() =>
      activeEngine.getBluetoothDevices();

  @override
  Future<void> setProximityEnabled(bool enabled) =>
      activeEngine.setProximityEnabled(enabled);

  @override
  Future<void> sendDtmf(String callId, String digit) =>
      activeEngine.sendDtmf(callId, digit);

  @override
  Future<void> blindTransfer(String callId, String target) =>
      activeEngine.blindTransfer(callId, target);

  @override
  Future<void> attendedTransfer(String primaryCallId, String consultCallId) =>
      activeEngine.attendedTransfer(primaryCallId, consultCallId);

  @override
  Future<void> mergeConference(String primaryCallId, String secondaryCallId) =>
      activeEngine.mergeConference(primaryCallId, secondaryCallId);

  @override
  Future<void> handleIncomingPush({
    required String callId,
    required String callerNumber,
    required String callerName,
    required String businessCallerId,
  }) =>
      activeEngine.handleIncomingPush(
        callId: callId,
        callerNumber: callerNumber,
        callerName: callerName,
        businessCallerId: businessCallerId,
      );

  @override
  Future<void> cancelCallAnsweredElsewhere(String callId) =>
      activeEngine.cancelCallAnsweredElsewhere(callId);

  @override
  void dispose() {
    _nativeRegSub.cancel();
    _demoRegSub.cancel();
    _nativeCallsSub.cancel();
    _demoCallsSub.cancel();
    _nativeBtSub.cancel();
    _demoBtSub.cancel();
    nativeEngine.dispose();
    demoEngine.dispose();
    _regController.close();
    _callsController.close();
    _btController.close();
  }
}

/// Deterministic SIP engine for unit/widget/integration tests and Pilot Demo mode.
class MockSipEngine implements SipEngineBridge {
  final _regController = StreamController<SipRegistrationState>.broadcast();
  final _callsController = StreamController<List<ActiveCall>>.broadcast();
  final _btController = StreamController<List<BluetoothDeviceItem>>.broadcast();

  SipRegistrationState _regState = SipRegistrationState.unregistered;
  final List<ActiveCall> _calls = [];
  List<BluetoothDeviceItem> _btDevices = const [];
  final List<String> sentDtmfLog = [];
  bool proximityEnabled = false;
  WazoProvisioningConfig? _lastConfig;
  int _counter = 0;

  @override
  Stream<SipRegistrationState> get registrationStream => _regController.stream;

  @override
  Stream<List<ActiveCall>> get callsStream => _callsController.stream;

  @override
  Stream<List<BluetoothDeviceItem>> get bluetoothDevicesStream =>
      _btController.stream;

  @override
  SipRegistrationState get currentRegistration => _regState;

  @override
  List<ActiveCall> get currentCalls => List.unmodifiable(_calls);

  @override
  List<BluetoothDeviceItem> get currentBluetoothDevices =>
      List.unmodifiable(_btDevices);

  void setMockBluetoothDevices(List<BluetoothDeviceItem> devices) {
    _btDevices = devices;
    _btController.add(List.unmodifiable(_btDevices));
  }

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
    for (var i = 0; i < _calls.length; i++) {
      if (_calls[i].state == CallState.active) {
        _calls[i] = _calls[i].copyWith(state: CallState.held);
      }
    }
    _counter++;
    final now = DateTime.now();
    final call = ActiveCall(
      callId: 'mock-call-$_counter',
      remoteNumber: destination,
      remoteName: displayName ?? destination,
      businessCallerId: businessCallerId,
      direction: CallDirection.outgoing,
      state: CallState.active,
      startedAt: now,
      connectedAt: now,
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
        _calls[i] = _calls[i].copyWith(
          state: CallState.active,
          connectedAt: _calls[i].connectedAt ?? DateTime.now(),
        );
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
  Future<void> setAudioRoute(String callId, AudioRoute route,
      {String? deviceId}) async {
    String? btName;
    if (route == AudioRoute.bluetooth && _btDevices.isNotEmpty) {
      final match = deviceId == null
          ? _btDevices.first
          : _btDevices.firstWhere((d) => d.id == deviceId,
              orElse: () => _btDevices.first);
      btName = match.name;
    }
    for (var i = 0; i < _calls.length; i++) {
      if (_calls[i].callId == callId) {
        _calls[i] = _calls[i].copyWith(
          audioRoute: route,
          bluetoothDeviceName: btName,
        );
      }
    }
    _emitCalls();
  }

  @override
  Future<List<BluetoothDeviceItem>> getBluetoothDevices() async => _btDevices;

  @override
  Future<void> setProximityEnabled(bool enabled) async {
    proximityEnabled = enabled;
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
  Future<void> mergeConference(String primaryCallId, String secondaryCallId) async {
    for (var i = 0; i < _calls.length; i++) {
      if (_calls[i].callId == primaryCallId ||
          _calls[i].callId == secondaryCallId) {
        _calls[i] = _calls[i].copyWith(state: CallState.active);
      }
    }
    _emitCalls();
  }

  @override
  void dispose() {
    _regController.close();
    _callsController.close();
    _btController.close();
  }
}
