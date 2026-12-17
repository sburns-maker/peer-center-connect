import 'package:flutter_test/flutter_test.dart';
import 'package:peer_center_connect/core/services/auth_service.dart';
import 'package:peer_center_connect/core/sip/sip_engine_bridge.dart';
import 'package:peer_center_connect/core/storage/secure_credential_store.dart';
import 'package:peer_center_connect/main.dart';

void main() {
  testWidgets('Pilot demo sign-in navigates to 5-tab business phone UI',
      (WidgetTester tester) async {
    final auth = AuthService(store: InMemoryCredentialStore());
    final sip = MockSipEngine();

    await tester.pumpWidget(
      PeerCenterConnectApp(authService: auth, sipEngine: sip),
    );
    await tester.pumpAndSettle();

    expect(find.text('Peer Center Connect'), findsOneWidget);
    expect(find.text('United Way Pilot Demo (Staff)'), findsOneWidget);

    await tester.ensureVisible(find.text('United Way Pilot Demo (Staff)'));
    await tester.tap(find.text('United Way Pilot Demo (Staff)'));
    await tester.pumpAndSettle();

    // Verify 5-tab bottom navigation
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Calls'), findsOneWidget);
    expect(find.text('Keypad'), findsOneWidget);
    expect(find.text('Contacts'), findsOneWidget);
    expect(find.text('Voicemail'), findsOneWidget);

    // Navigate to Contacts and verify United Way staff
    await tester.tap(find.text('Contacts'));
    await tester.pumpAndSettle();
    expect(find.text('David Kowalski'), findsOneWidget);

    // Navigate to Voicemail
    await tester.tap(find.text('Voicemail'));
    await tester.pumpAndSettle();
    expect(find.text('Somerset Clinic Partner'), findsOneWidget);
  });
}
