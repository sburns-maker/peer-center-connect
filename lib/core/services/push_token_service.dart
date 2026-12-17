import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/auth_models.dart';
import '../sip/sip_engine_bridge.dart';
import 'wazo_api_client.dart';

/// Platform abstraction for FCM / PushKit token operations so tests run
/// deterministically without a live Play Services runtime.
abstract class PushTokenPlatformBridge {
  Stream<String> get tokenRefreshStream;
  Future<Map<String, dynamic>> initFcm();
  Future<String?> fetchFcmToken();
  Future<void> deleteFcmToken();
  Future<bool> consumePendingRevocation();
}

class MethodChannelPushTokenBridge implements PushTokenPlatformBridge {
  final MethodChannelSipEngine _engine;

  MethodChannelPushTokenBridge(this._engine);

  @override
  Stream<String> get tokenRefreshStream => _engine.fcmTokenStream;

  @override
  Future<Map<String, dynamic>> initFcm() => _engine.initFcm();

  @override
  Future<String?> fetchFcmToken() => _engine.fetchFcmToken();

  @override
  Future<void> deleteFcmToken() => _engine.deleteFcmToken();

  @override
  Future<bool> consumePendingRevocation() => _engine.consumePendingRevocation();
}

/// Manages FCM device token initialization, registration to Peer Center HQ & Wazo,
/// automatic `onNewToken` refresh uploads, and cleanup on sign-out / revocation.
class PushTokenService {
  final PushTokenPlatformBridge? _platformBridge;
  final WazoApiClient _wazoClient;
  final http.Client _http;
  final VoidCallback? onSessionRevoked;
  final bool syncDirectToWazo;

  StreamSubscription<String>? _refreshSub;
  AuthSession? _activeSession;
  String? _activeHqBaseUrl;
  String? _lastRegisteredKey;

  PushTokenService({
    required PushTokenPlatformBridge? platformBridge,
    required WazoApiClient wazoClient,
    http.Client? httpClient,
    this.onSessionRevoked,
    this.syncDirectToWazo = true,
  })  : _platformBridge = platformBridge,
        _wazoClient = wazoClient,
        _http = httpClient ?? http.Client();

  String get _platformName =>
      defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';

  Future<void> bindSession(
    AuthSession? session, {
    required String hqBaseUrl,
  }) async {
    await _refreshSub?.cancel();
    _refreshSub = null;

    if (session == null) {
      final prevSession = _activeSession;
      final prevHq = _activeHqBaseUrl;
      _activeSession = null;
      _activeHqBaseUrl = null;
      _lastRegisteredKey = null;

      if (prevSession != null && !prevSession.isDemoMode) {
        if (prevHq != null && prevHq.isNotEmpty) {
          try {
            await _http.delete(
              Uri.parse('$prevHq/api/v1/mobile/devices/push-token'),
              headers: {
                'Content-Type': 'application/json',
                'Authorization': 'Bearer ${prevSession.accessToken}',
              },
              body: jsonEncode({
                'device_id': prevSession.deviceId,
                'platform': _platformName,
              }),
            );
          } catch (_) {}
        }
        if (syncDirectToWazo && prevSession.wazo.apiBaseUrl.isNotEmpty) {
          try {
            await _wazoClient.unregisterPushToken(prevSession);
          } catch (_) {}
        }
        try {
          await _platformBridge?.deleteFcmToken();
        } catch (_) {}
      }
      return;
    }

    if (session.isDemoMode) {
      _activeSession = null;
      _activeHqBaseUrl = null;
      _lastRegisteredKey = null;
      return;
    }

    _activeSession = session;
    _activeHqBaseUrl = hqBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');

    final bridge = _platformBridge;
    if (bridge == null) return;

    try {
      if (await bridge.consumePendingRevocation()) {
        onSessionRevoked?.call();
        return;
      }
    } catch (_) {}

    try {
      await bridge.initFcm();
    } catch (_) {}

    _refreshSub = bridge.tokenRefreshStream.listen((newToken) {
      if (newToken.isNotEmpty && _activeSession != null) {
        unawaited(
          registerToken(
            _activeSession!,
            hqBaseUrl: _activeHqBaseUrl ?? hqBaseUrl,
            token: newToken,
          ),
        );
      }
    });

    try {
      final token = await bridge.fetchFcmToken();
      if (token != null && token.isNotEmpty) {
        await registerToken(session, hqBaseUrl: _activeHqBaseUrl!, token: token);
      }
    } catch (_) {}
  }

  Future<bool> registerToken(
    AuthSession session, {
    required String hqBaseUrl,
    required String token,
  }) async {
    if (session.isDemoMode || token.trim().isEmpty) return false;

    final trimmedHq = hqBaseUrl.trim().replaceAll(RegExp(r'/+$'), '');
    final regKey = '${session.tenant.id}:${session.deviceId}:$token';
    if (_lastRegisteredKey == regKey) return true;

    var hqOk = false;
    try {
      final res = await _http.post(
        Uri.parse('$trimmedHq/api/v1/mobile/devices/push-token'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${session.accessToken}',
        },
        body: jsonEncode({
          'device_id': session.deviceId,
          'platform': _platformName,
          'push_token': token,
          'tenant_id': session.tenant.id,
        }),
      );
      if (res.statusCode == 401) {
        onSessionRevoked?.call();
        return false;
      }
      hqOk = res.statusCode >= 200 && res.statusCode < 300;
    } catch (_) {
      hqOk = false;
    }

    var wazoOk = false;
    if (syncDirectToWazo && session.wazo.apiBaseUrl.isNotEmpty) {
      try {
        await _wazoClient.registerPushToken(
          session,
          token: token,
          platform: _platformName,
        );
        wazoOk = true;
      } catch (_) {
        wazoOk = false;
      }
    }

    if (hqOk || wazoOk) {
      _lastRegisteredKey = regKey;
      return true;
    }
    return false;
  }

  void dispose() {
    _refreshSub?.cancel();
    _refreshSub = null;
  }
}
