import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:peer_center_connect/core/models/auth_models.dart';
import 'package:peer_center_connect/core/services/auth_service.dart';
import 'package:peer_center_connect/core/sip/sip_engine_bridge.dart';
import 'package:peer_center_connect/core/storage/secure_credential_store.dart';
import 'package:peer_center_connect/main.dart';

const bool _captureScreenshots = bool.fromEnvironment('CAPTURE_SCREENSHOTS');

Future<void> _loadSdkFontsIfAvailable() async {
  final candidates = [
    Platform.environment['FLUTTER_ROOT'],
    '/opt/homebrew/share/flutter',
  ].whereType<String>();

  for (final root in candidates) {
    final fontDir = Directory('$root/bin/cache/artifacts/material_fonts');
    if (!fontDir.existsSync()) continue;

    final roboto = FontLoader('Roboto');
    for (final fileName in [
      'Roboto-Regular.ttf',
      'Roboto-Medium.ttf',
      'Roboto-Bold.ttf',
    ]) {
      final f = File('${fontDir.path}/$fileName');
      if (f.existsSync()) {
        final bytes = f.readAsBytesSync();
        roboto.addFont(Future.value(ByteData.sublistView(bytes)));
      }
    }
    await roboto.load();

    final iconsFile = File('${fontDir.path}/MaterialIcons-Regular.otf');
    if (iconsFile.existsSync()) {
      final icons = FontLoader('MaterialIcons');
      final bytes = iconsFile.readAsBytesSync();
      icons.addFont(Future.value(ByteData.sublistView(bytes)));
      await icons.load();
    }
    return;
  }
}

void main() {
  testWidgets('Render key Peer Center Connect screens cleanly (and capture PNGs)',
      (WidgetTester tester) async {
    if (_captureScreenshots) {
      await _loadSdkFontsIfAvailable();
      await tester.pump();
    }

    tester.view.physicalSize = const Size(780, 1688);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final auth = AuthService(store: InMemoryCredentialStore());
    final sip = MockSipEngine();

    await tester.pumpWidget(
      PeerCenterConnectApp(authService: auth, sipEngine: sip),
    );
    await tester.pumpAndSettle();

    Future<void> maybeSnap(Finder finder, String fileName) async {
      if (_captureScreenshots) {
        await expectLater(
          finder,
          matchesGoldenFile('../docs/screenshots/$fileName'),
        );
      }
    }

    // 1. Sign In screen
    expect(find.text('Peer Center Connect'), findsOneWidget);
    await maybeSnap(find.byType(PeerCenterConnectApp), '01_sign_in.png');

    // Sign into United Way Pilot Demo (Admin so admin console is visible)
    await auth.enterUnitedWayPilotDemo(role: UserRole.admin);
    await tester.pumpAndSettle();

    // 2. Home Tab (Light)
    expect(find.text('Connected · Ready for Business Calls'), findsOneWidget);
    await maybeSnap(find.byType(PeerCenterConnectApp), '02_home_light.png');

    // 3. Keypad Tab
    await tester.tap(find.text('Keypad'));
    await tester.pumpAndSettle();
    final keypadGrid = find.byType(GridView);
    await tester.tap(find.descendant(of: keypadGrid, matching: find.text('1')));
    await tester.tap(find.descendant(of: keypadGrid, matching: find.text('0')));
    await tester.tap(find.descendant(of: keypadGrid, matching: find.text('2')));
    await tester.pumpAndSettle();
    expect(find.text('102'), findsOneWidget);
    await maybeSnap(find.byType(PeerCenterConnectApp), '03_keypad.png');

    // 4. Contacts Tab
    await tester.tap(find.text('Contacts'));
    await tester.pumpAndSettle();
    expect(find.text('David Kowalski'), findsOneWidget);
    await maybeSnap(find.byType(PeerCenterConnectApp), '04_contacts.png');

    // 5. Voicemail Tab
    await tester.tap(find.text('Voicemail'));
    await tester.pumpAndSettle();
    expect(find.text('Somerset Clinic Partner'), findsOneWidget);
    await maybeSnap(find.byType(PeerCenterConnectApp), '05_voicemail.png');

    // 6. Settings & Admin Console
    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings & Profile'));
    await tester.pumpAndSettle();
    expect(find.text('Settings & Profile'), findsOneWidget);
    await maybeSnap(find.byType(MaterialApp), '06_settings_admin.png');
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    // 7. Active Call screen
    await sip.placeCall(
      destination: '102',
      businessCallerId: '+18145550101',
      displayName: 'David Kowalski',
    );
    await tester.pumpAndSettle();
    expect(find.text('David Kowalski'), findsOneWidget);
    await maybeSnap(find.byType(PeerCenterConnectApp), '07_active_call.png');
    await sip.hangupCall('mock-call-1');
    await tester.pumpAndSettle();

    // 8. Dark mode Home screen
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpAndSettle();
    await maybeSnap(find.byType(PeerCenterConnectApp), '08_home_dark.png');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpAndSettle();
  });
}
