import 'dart:async';
import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:peer_center_connect/core/models/auth_models.dart';
import 'package:peer_center_connect/core/services/pilot_demo_data.dart';
import 'package:peer_center_connect/core/services/push_token_service.dart';
import 'package:peer_center_connect/core/services/wazo_api_client.dart';
import 'package:peer_center_connect/core/sip/sip_engine_bridge.dart';

class _FakePushTokenBridge implements PushTokenPlatformBridge {
  final _refreshController = StreamController<String>.broadcast();
  String? currentToken;
  bool pendingRevocation = false;
  int initCalls = 0;
  int fetchCalls = 0;
  int deleteCalls = 0;

  void emitRefresh(String token) => _refreshController.add(token);

  @override
  Stream<String> get tokenRefreshStream => _refreshController.stream;

  @override
  Future<Map<String, dynamic>> initFcm() async {
    initCalls++;
    return {'configured': true, 'projectId': 'peer-center-connect'};
  }

  @override
  Future<String?> fetchFcmToken() async {
    fetchCalls++;
    return currentToken;
  }

  @override
  Future<void> deleteFcmToken() async {
    deleteCalls++;
    currentToken = null;
  }

  @override
  Future<bool> consumePendingRevocation() async {
    final v = pendingRevocation;
    pendingRevocation = false;
    return v;
  }

  Future<void> dispose() => _refreshController.close();
}

AuthSession _liveSession() {
  final demo = PilotDemoData.createDemoSession(deviceId: 'dev-live-1');
  return AuthSession(
    accessToken: 'hq-live-token',
    refreshToken: 'hq-live-refresh',
    deviceId: 'dev-live-1',
    expiresAt: DateTime.now().add(const Duration(hours: 8)),
    tenant: demo.tenant,
    user: demo.user,
    wazo: demo.wazo,
    isDemoMode: false,
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PushTokenService & FCM lifecycle', () {
    test('Live session initializes FCM, registers initial & refreshed tokens, and unregisters on sign-out',
        () async {
      final bridge = _FakePushTokenBridge()..currentToken = 'fcm-tok-v1';
      final hqRequests = <Map<String, dynamic>>[];
      final wazoRequests = <Map<String, dynamic>>[];

      final mockHttp = MockClient((req) async {
        final decoded = req.body.isNotEmpty
            ? jsonDecode(req.body) as Map<String, dynamic>
            : <String, dynamic>{};
        if (req.url.path == '/api/v1/mobile/devices/push-token') {
          hqRequests.add({'method': req.method, ...decoded});
          return http.Response('{"status":"registered"}', 200);
        }
        if (req.url.path == '/api/auth/0.1/users/me/external/mobile') {
          wazoRequests.add({'method': req.method, ...decoded});
          return http.Response('{}', 204);
        }
        return http.Response('Not found', 404);
      });

      final service = PushTokenService(
        platformBridge: bridge,
        wazoClient: WazoApiClient(httpClient: mockHttp),
        httpClient: mockHttp,
      );

      final session = _liveSession();
      await service.bindSession(session, hqBaseUrl: 'https://hq.example.org');

      expect(bridge.initCalls, 1);
      expect(bridge.fetchCalls, 1);
      expect(hqRequests.length, 1);
      expect(hqRequests.first['method'], 'POST');
      expect(hqRequests.first['push_token'], 'fcm-tok-v1');
      expect(wazoRequests.length, 1);
      expect(wazoRequests.first['method'], 'POST');
      expect(wazoRequests.first['token'], 'fcm-tok-v1');

      // Duplicate token does not trigger redundant network calls
      final dup = await service.registerToken(
        session,
        hqBaseUrl: 'https://hq.example.org',
        token: 'fcm-tok-v1',
      );
      expect(dup, isTrue);
      expect(hqRequests.length, 1);

      // Token refresh uploads updated token
      bridge.emitRefresh('fcm-tok-v2');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(hqRequests.length, 2);
      expect(hqRequests.last['push_token'], 'fcm-tok-v2');
      expect(wazoRequests.length, 2);
      expect(wazoRequests.last['token'], 'fcm-tok-v2');

      // Sign-out unregisters HQ, Wazo, and local FCM token
      await service.bindSession(null, hqBaseUrl: 'https://hq.example.org');
      expect(bridge.deleteCalls, 1);
      expect(hqRequests.last['method'], 'DELETE');
      expect(wazoRequests.last['method'], 'DELETE');

      service.dispose();
      await bridge.dispose();
    });

    test('Demo session never initializes FCM or uploads device tokens', () async {
      final bridge = _FakePushTokenBridge()..currentToken = 'fcm-demo';
      var httpCount = 0;
      final mockHttp = MockClient((_) async {
        httpCount++;
        return http.Response('{}', 200);
      });

      final service = PushTokenService(
        platformBridge: bridge,
        wazoClient: WazoApiClient(httpClient: mockHttp),
        httpClient: mockHttp,
      );

      final demo = PilotDemoData.createDemoSession(deviceId: 'demo-dev');
      await service.bindSession(demo, hqBaseUrl: 'https://hq.example.org');

      expect(bridge.initCalls, 0);
      expect(bridge.fetchCalls, 0);
      expect(httpCount, 0);

      service.dispose();
      await bridge.dispose();
    });

    test('401 on push-token registration or pending native revocation triggers onSessionRevoked',
        () async {
      final bridge = _FakePushTokenBridge()..pendingRevocation = true;
      var revokedCount = 0;
      final mockHttp = MockClient((_) async => http.Response('{}', 401));

      final service = PushTokenService(
        platformBridge: bridge,
        wazoClient: WazoApiClient(httpClient: mockHttp),
        httpClient: mockHttp,
        onSessionRevoked: () => revokedCount++,
      );

      final session = _liveSession();
      await service.bindSession(session, hqBaseUrl: 'https://hq.example.org');
      expect(revokedCount, 1);

      bridge.currentToken = 'tok-after-401';
      await service.bindSession(session, hqBaseUrl: 'https://hq.example.org');
      expect(revokedCount, 2);

      service.dispose();
      await bridge.dispose();
    });

    test('MethodChannelSipEngine dispatches initFcm, getFcmToken, deleteFcmToken, and device_revoked events',
        () async {
      const methodChannel = MethodChannel(MethodChannelSipEngine.methodChannelName);
      const eventChannelName = MethodChannelSipEngine.eventChannelName;
      final methods = <String>[];

      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(methodChannel, (call) async {
        methods.add(call.method);
        switch (call.method) {
          case 'initFcm':
            return {'configured': true, 'projectId': 'peer-center-connect'};
          case 'getFcmToken':
            return 'native-fcm-token-123';
          case 'consumePendingRevocation':
            return false;
          default:
            return null;
        }
      });

      final engine = MethodChannelSipEngine();
      final status = await engine.initFcm();
      expect(status['projectId'], 'peer-center-connect');
      expect(await engine.fetchFcmToken(), 'native-fcm-token-123');
      expect(await engine.consumePendingRevocation(), isFalse);
      await engine.deleteFcmToken();
      expect(
        methods,
        containsAll(['initFcm', 'getFcmToken', 'consumePendingRevocation', 'deleteFcmToken']),
      );

      // Verify event stream handling for fcm_token and device_revoked
      final tokens = <String>[];
      var revokedEvents = 0;
      final subTok = engine.fcmTokenStream.listen(tokens.add);
      final subRev = engine.deviceRevokedStream.listen((_) => revokedEvents++);

      const codec = StandardMethodCodec();
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        eventChannelName,
        codec.encodeSuccessEnvelope({'type': 'fcm_token', 'detail': 'rotated-tok'}),
        (_) {},
      );
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
        eventChannelName,
        codec.encodeSuccessEnvelope({'type': 'device_revoked', 'detail': 'evt-9'}),
        (_) {},
      );
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(tokens, ['rotated-tok']);
      expect(revokedEvents, 1);

      await subTok.cancel();
      await subRev.cancel();
      engine.dispose();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(methodChannel, null);
    });
  });
}
