import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peer_center_connect/core/models/call_models.dart';
import 'package:peer_center_connect/core/services/pilot_demo_data.dart';
import 'package:peer_center_connect/core/sip/sip_engine_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('MethodChannelSipEngine & SessionRoutingSipEngine', () {
    const channel = MethodChannel(MethodChannelSipEngine.methodChannelName);
    final invokedCalls = <MethodCall>[];

    setUp(() {
      invokedCalls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
        invokedCalls.add(call);
        if (call.method == 'placeCall') return 'native-call-42';
        if (call.method == 'getEngineInfo') {
          return 'baresip 4.14.0 / libre 4.14.0 / OpenSSL 3.3.2 / Opus 1.5.2';
        }
        return null;
      });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    test('SessionRoutingSipEngine routes live sessions to native engine and demo to mock',
        () async {
      final native = MethodChannelSipEngine();
      final mock = MockSipEngine();
      final router = SessionRoutingSipEngine(
        nativeEngine: native,
        demoEngine: mock,
      );

      final config =
          PilotDemoData.createDemoSession(deviceId: 'test-dev').wazo;

      // Live / production session must route to MethodChannelSipEngine
      router.setDemoMode(false);
      expect(router.isDemoActive, isFalse);
      expect(router.activeEngine, same(native));

      await router.register(config, mobility: true);
      expect(invokedCalls.any((c) => c.method == 'register'), isTrue);

      final placed = await router.placeCall(
        destination: '102',
        businessCallerId: '+18145550101',
        displayName: 'David Kowalski',
      );
      expect(placed.callId, 'native-call-42');
      expect(invokedCalls.any((c) => c.method == 'placeCall'), isTrue);

      await router.setHold(placed.callId, true);
      await router.sendDtmf(placed.callId, '9');
      await router.blindTransfer(placed.callId, '103');
      await router.hangupCall(placed.callId);

      expect(
        invokedCalls.map((c) => c.method),
        containsAll(['register', 'placeCall', 'setHold', 'sendDtmf', 'blindTransfer', 'hangupCall']),
      );

      // Demo session routes exclusively to MockSipEngine without touching native channel
      final beforeCount = invokedCalls.length;
      router.setDemoMode(true);
      expect(router.isDemoActive, isTrue);
      expect(router.activeEngine, same(mock));

      await router.register(config, mobility: true);
      expect(invokedCalls.length, beforeCount);
      expect(router.currentRegistration, SipRegistrationState.registered);

      router.dispose();
    });
  });
}
