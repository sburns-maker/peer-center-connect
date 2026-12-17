import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:peer_center_connect/core/models/auth_models.dart';
import 'package:peer_center_connect/core/services/auth_service.dart';
import 'package:peer_center_connect/core/services/pilot_demo_data.dart';
import 'package:peer_center_connect/core/storage/secure_credential_store.dart';

void main() {
  group('AuthService & Tenant Isolation', () {
    test('United Way pilot dataset matches customer profile', () {
      const tenant = PilotDemoData.unitedWayTenant;
      final staff = PilotDemoData.staffDirectory();
      final distinctDids =
          staff.map((s) => s.directDid).whereType<String>().toSet();
      final mobileUsers = staff.where((s) => s.hasMobileSoftphone).toList();

      expect(tenant.locations.length, 2);
      expect(staff.length, 14);
      expect(distinctDids.length, 13);
      expect(mobileUsers.length, 6);
      expect(staff.every((s) => s.tenantId == tenant.id), isTrue);
    });

    test('Sign in stores session securely and remote revocation wipes it',
        () async {
      final store = InMemoryCredentialStore();
      final demo = PilotDemoData.createDemoSession(deviceId: 'test-device-001');
      final mockHttp = MockClient((request) async {
        expect(request.url.path, '/api/v1/mobile/auth/login');
        return http.Response(jsonEncode(demo.toJson()), 200);
      });

      final auth = AuthService(store: store, httpClient: mockHttp);
      await auth.signInWithCredentials(
        email: 'karen.miller@uwsa-pilot.example.org',
        password: 'correct-password',
      );

      expect(auth.isAuthenticated, isTrue);
      expect(await store.loadSession(), isNotNull);

      await auth.handleRemoteRevocation();
      expect(auth.isAuthenticated, isFalse);
      expect(await store.loadSession(), isNull);
    });

    test('Accepting organization invitation provisions session', () async {
      final store = InMemoryCredentialStore();
      final demo = PilotDemoData.createDemoSession(
        deviceId: 'test-device-001',
        role: UserRole.member,
      );
      final mockHttp = MockClient((request) async {
        expect(request.url.path, '/api/v1/mobile/auth/invite/accept');
        return http.Response(jsonEncode(demo.toJson()), 200);
      });

      final auth = AuthService(store: store, httpClient: mockHttp);
      await auth.acceptInvitation(inviteToken: 'INVITE-UWSA-2026');
      expect(auth.isAuthenticated, isTrue);
      expect(auth.session?.user.extension, '101');
    });
  });
}
