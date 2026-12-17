import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peer_center_connect/core/models/auth_models.dart';
import 'package:peer_center_connect/core/models/call_models.dart';
import 'package:peer_center_connect/core/services/auth_service.dart';
import 'package:peer_center_connect/core/services/call_controller.dart';
import 'package:peer_center_connect/core/services/pilot_demo_data.dart';
import 'package:peer_center_connect/core/sip/sip_engine_bridge.dart';
import 'package:peer_center_connect/core/storage/secure_credential_store.dart';
import 'package:peer_center_connect/core/utils/log_redactor.dart';
import 'package:peer_center_connect/main.dart';

void main() {
  group('1.0 Core & UI Features', () {
    test('Presence DND auto-declines incoming calls and logs them', () async {
      final sip = MockSipEngine();
      final controller = CallController(sipEngine: sip);
      await controller.bindSession(
        PilotDemoData.createDemoSession(deviceId: 'dev-1'),
      );

      controller.setPresence(UserPresence.dnd);
      await controller.simulateIncomingCall(
        callerNumber: '+18145550177',
        callerName: 'Partner Org',
      );
      expect(controller.activeCalls, isEmpty);
      expect(controller.history.first.outcome, CallOutcome.declined);

      controller.dispose();
      sip.dispose();
    });

    test('Authorized caller ID selection rejects unauthorized line IDs',
        () async {
      final sip = MockSipEngine();
      final controller = CallController(sipEngine: sip);
      await controller.bindSession(
        PilotDemoData.createDemoSession(deviceId: 'dev-1'),
      );

      expect(controller.authorizedLines.length, 3);
      controller.selectOutboundLine('line-somerset');
      final call = await controller.placeBusinessCall('102');
      expect(call.businessCallerId, '+18145550110');

      expect(
        () => controller.selectOutboundLine('spoofed-line'),
        throwsArgumentError,
      );

      controller.dispose();
      sip.dispose();
    });

    test('Directory resolution, swap calls, Bluetooth selection, and proximity sync',
        () async {
      final sip = MockSipEngine();
      sip.setMockBluetoothDevices(const [
        BluetoothDeviceItem(id: 'bt-1', name: 'Galaxy Buds2 Pro'),
      ]);
      final controller = CallController(sipEngine: sip);
      await controller.bindSession(
        PilotDemoData.createDemoSession(deviceId: 'dev-1'),
      );
      controller.updateDirectory(PilotDemoData.staffDirectory());

      expect(controller.resolveDisplayName('102'), 'David Kowalski');

      final c1 = await controller.placeBusinessCall('102');
      expect(c1.remoteName, 'David Kowalski');
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(sip.proximityEnabled, isTrue);

      await controller.toggleSpeaker(c1.callId, true);
      expect(sip.proximityEnabled, isFalse);

      await controller.selectBluetooth(c1.callId, deviceId: 'bt-1');
      expect(
        controller.activeCalls.first.bluetoothDeviceName,
        'Galaxy Buds2 Pro',
      );

      final c2 = await controller.placeBusinessCall('103');
      expect(controller.activeCalls.length, 2);
      await controller.swapCalls();
      expect(
        controller.activeCalls.firstWhere((c) => c.callId == c1.callId).state,
        CallState.active,
      );
      expect(
        controller.activeCalls.firstWhere((c) => c.callId == c2.callId).state,
        CallState.held,
      );

      controller.dispose();
      sip.dispose();
    });

    test('LogRedactor masks bearer tokens, SIP passwords, and phone numbers', () {
      const raw =
          'Authorization: Bearer abc123SECRET auth_pass=s3cr3t calling +18145550101';
      final cleaned = LogRedactor.sanitize(raw);
      expect(cleaned, isNot(contains('abc123SECRET')));
      expect(cleaned, isNot(contains('s3cr3t')));
      expect(cleaned, isNot(contains('5550101')));
      expect(cleaned, contains('[REDACTED]'));
    });

    testWidgets(
        'Samsung 3x2 active call grid, minimize banner, and searchable history work',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(780, 1688);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final auth = AuthService(store: InMemoryCredentialStore());
      final sip = MockSipEngine();
      await tester.pumpWidget(
        PeerCenterConnectApp(authService: auth, sipEngine: sip),
      );
      await auth.enterUnitedWayPilotDemo(role: UserRole.member);
      await tester.pumpAndSettle();

      // Home displays 2-column Favorites grid and Available/Away/DND controls
      expect(find.text('Available'), findsOneWidget);
      expect(find.text('Away'), findsOneWidget);
      expect(find.text('DND'), findsOneWidget);

      // Search Calls tab
      await tester.tap(find.text('Calls'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Cambria');
      await tester.pumpAndSettle();
      expect(find.text('Cambria County Foundation'), findsOneWidget);
      expect(find.text('Somerset Clinic Partner'), findsNothing);

      // Dial extension 102 from Keypad -> resolves David Kowalski and shows 3x2 grid
      await tester.tap(find.text('Keypad'));
      await tester.pumpAndSettle();
      final keypadGrid = find.byType(GridView);
      await tester.tap(find.descendant(of: keypadGrid, matching: find.text('1')));
      await tester.tap(find.descendant(of: keypadGrid, matching: find.text('0')));
      await tester.tap(find.descendant(of: keypadGrid, matching: find.text('2')));
      await tester.pumpAndSettle();
      expect(find.text('David Kowalski'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.call_rounded));
      await tester.pumpAndSettle();

      // Verify 6 Samsung-style controls in 3x2 grid
      expect(find.text('Mute'), findsOneWidget);
      expect(find.text('Keypad'), findsOneWidget);
      expect(find.text('Speaker'), findsOneWidget);
      expect(find.text('Bluetooth'), findsOneWidget);
      expect(find.text('Hold'), findsOneWidget);
      expect(find.text('Transfer'), findsOneWidget);

      // Minimize call and verify persistent return banner above tabs
      await tester.tap(find.byTooltip('Minimize call'));
      await tester.pumpAndSettle();
      expect(find.text('Tap to return to call · David Kowalski'), findsOneWidget);

      // Tap banner to restore active call screen
      await tester.tap(find.text('Tap to return to call · David Kowalski'));
      await tester.pumpAndSettle();
      expect(find.text('Transfer'), findsOneWidget);

      // Open Transfer dialog, search organization directory, select Rachel Alvarez (103), and blind transfer
      await tester.tap(find.byIcon(Icons.phone_forwarded));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Rachel',
      );
      await tester.pumpAndSettle();
      expect(find.text('Rachel Alvarez'), findsOneWidget);
      await tester.tap(find.text('Rachel Alvarez'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Blind Transfer'));
      await tester.pumpAndSettle();
      expect(sip.currentCalls, isEmpty);
    });
  });
}
