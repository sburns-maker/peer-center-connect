import 'package:flutter_test/flutter_test.dart';
import 'package:peer_center_connect/core/models/call_models.dart';
import 'package:peer_center_connect/core/services/call_controller.dart';
import 'package:peer_center_connect/core/services/pilot_demo_data.dart';
import 'package:peer_center_connect/core/sip/sip_engine_bridge.dart';

void main() {
  late MockSipEngine sip;
  late CallController controller;

  setUp(() async {
    sip = MockSipEngine();
    controller = CallController(sipEngine: sip);
    await controller.bindSession(
      PilotDemoData.createDemoSession(deviceId: 'test-dev'),
    );
  });

  tearDown(() {
    controller.dispose();
    sip.dispose();
  });

  test('Outgoing call uses authorized business Caller ID', () async {
    final call = await controller.placeBusinessCall('102', displayName: 'David');
    expect(call.businessCallerId, '+18145550101');
    expect(call.remoteNumber, '102');
    expect(controller.activeCalls.length, 1);
  });

  test('Hold, mute, audio route, DTMF, and multi-call handling work', () async {
    final c1 = await controller.placeBusinessCall('102');
    await controller.toggleMute(c1.callId, true);
    await controller.setAudioRoute(c1.callId, AudioRoute.bluetooth);
    await controller.sendDtmf(c1.callId, '5');

    expect(controller.activeCalls.first.isMuted, isTrue);
    expect(controller.activeCalls.first.audioRoute, AudioRoute.bluetooth);
    expect(sip.sentDtmfLog, contains('${c1.callId}:5'));

    // Placing a second call places the first call on hold
    final c2 = await controller.placeBusinessCall('103');
    expect(controller.activeCalls.length, 2);
    expect(
      controller.activeCalls.firstWhere((c) => c.callId == c1.callId).state,
      CallState.held,
    );
    expect(
      controller.activeCalls.firstWhere((c) => c.callId == c2.callId).state,
      CallState.active,
    );

    await controller.attendedTransfer(c1.callId, c2.callId);
    expect(controller.activeCalls, isEmpty);
  });

  test('Incoming push deduplicates and cancels cleanly when answered elsewhere',
      () async {
    await sip.handleIncomingPush(
      callId: 'push-99',
      callerNumber: '+18145550155',
      callerName: 'Community Partner',
      businessCallerId: '+18145550101',
    );
    // Duplicate push for same callId should not create a second call
    await sip.handleIncomingPush(
      callId: 'push-99',
      callerNumber: '+18145550155',
      callerName: 'Community Partner',
      businessCallerId: '+18145550101',
    );
    expect(controller.activeCalls.length, 1);

    await controller.cancelAnsweredElsewhere('push-99');
    expect(controller.activeCalls, isEmpty);
  });

  test('Network interruption transitions to reconnecting and recovers',
      () async {
    expect(controller.registrationState, SipRegistrationState.registered);
    await controller.notifyNetworkChange(hasConnectivity: false);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(controller.registrationState, SipRegistrationState.reconnecting);

    await controller.notifyNetworkChange(hasConnectivity: true);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(controller.registrationState, SipRegistrationState.registered);
  });

  test('Emergency 911 throws EmergencyNumberException for native handoff',
      () async {
    expect(
      () => controller.placeBusinessCall('911'),
      throwsA(isA<EmergencyNumberException>()),
    );
  });
}
