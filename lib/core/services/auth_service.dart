import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import '../models/auth_models.dart';
import '../storage/secure_credential_store.dart';
import 'pilot_demo_data.dart';

class AuthException implements Exception {
  final String message;
  const AuthException(this.message);
  @override
  String toString() => message;
}

class AuthService extends ChangeNotifier {
  final SecureCredentialStore _store;
  final http.Client _http;
  String hqBaseUrl;

  AuthSession? _session;
  bool _isLoading = false;

  AuthService({
    required SecureCredentialStore store,
    http.Client? httpClient,
    this.hqBaseUrl = 'https://peercenterhq.com',
  })  : _store = store,
        _http = httpClient ?? http.Client();

  void setHqBaseUrl(String url) {
    final trimmed = url.trim().replaceAll(RegExp(r'/+$'), '');
    if (trimmed.isNotEmpty) {
      hqBaseUrl = trimmed;
      notifyListeners();
    }
  }

  AuthSession? get session => _session;
  bool get isAuthenticated => _session != null && !_session!.isExpired;
  bool get isPhoneOnly => _session?.user.role == UserRole.phoneOnly;
  bool get isLoading => _isLoading;

  AuthSession _validatedSession(Map<String, dynamic> data) {
    final session = AuthSession.fromJson(data);
    if (session.tenant.id.trim().isEmpty ||
        session.user.extension.trim().isEmpty ||
        !session.user.softphoneEnabled) {
      throw const AuthException(
          'Account is missing tenant assignment, extension, or softphone permission.');
    }
    return session;
  }

  Future<void> restoreSession() async {
    _isLoading = true;
    notifyListeners();
    try {
      final loaded = await _store.loadSession();
      if (loaded != null && !loaded.isExpired) {
        _session = loaded;
      } else if (loaded != null && loaded.isExpired) {
        await _store.clearAll();
        _session = null;
      }
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Signs in with Peer Center HQ credentials.
  /// Never exposes SIP passwords or server addresses to the user.
  Future<void> signInWithCredentials({
    required String email,
    required String password,
  }) async {
    if (email.trim().isEmpty || password.isEmpty) {
      throw const AuthException('Email and password are required.');
    }
    _isLoading = true;
    notifyListeners();
    try {
      final deviceId = await _store.getOrCreateDeviceId();
      final uri = Uri.parse('$hqBaseUrl/api/v1/mobile/auth/login');
      final response = await _http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'email': email.trim(),
          'password': password,
          'device_id': deviceId,
          'platform': defaultTargetPlatform.name,
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body) as Map<String, dynamic>;
        final session = _validatedSession(data);
        await _store.saveSession(session);
        _session = session;
      } else if (response.statusCode == 401 || response.statusCode == 403) {
        throw const AuthException(
            'Invalid credentials or mobile softphone access not enabled.');
      } else {
        throw AuthException(
            'Peer Center HQ returned HTTP ${response.statusCode}.');
      }
    } on AuthException {
      rethrow;
    } catch (e) {
      throw AuthException(
          'Unable to reach Peer Center HQ ($hqBaseUrl). Use Pilot Demo Mode if testing offline.');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Accepts an organization invitation token issued by Peer Center HQ.
  Future<void> acceptInvitation({required String inviteToken}) async {
    if (inviteToken.trim().isEmpty) {
      throw const AuthException('Invitation code is required.');
    }
    _isLoading = true;
    notifyListeners();
    try {
      final deviceId = await _store.getOrCreateDeviceId();
      final uri = Uri.parse('$hqBaseUrl/api/v1/mobile/auth/invite/accept');
      final response = await _http.post(
        uri,
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'invite_token': inviteToken.trim(),
          'device_id': deviceId,
          'platform': defaultTargetPlatform.name,
        }),
      );
      if (response.statusCode == 200) {
        final session = _validatedSession(
            jsonDecode(response.body) as Map<String, dynamic>);
        await _store.saveSession(session);
        _session = session;
      } else {
        throw const AuthException('Invitation code is invalid or expired.');
      }
    } on AuthException {
      rethrow;
    } catch (_) {
      throw const AuthException('Unable to verify invitation with Peer Center HQ.');
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Launches the disposable United Way of the Southern Alleghenies pilot demo.
  Future<void> enterUnitedWayPilotDemo({UserRole role = UserRole.member}) async {
    _isLoading = true;
    notifyListeners();
    try {
      final deviceId = await _store.getOrCreateDeviceId();
      final demo = PilotDemoData.createDemoSession(
        deviceId: deviceId,
        role: role,
      );
      await _store.saveSession(demo);
      _session = demo;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Signs out and revokes local credentials (and notifies Peer Center HQ if online).
  Future<void> signOut({bool revokeRemote = true}) async {
    final current = _session;
    _session = null;
    await _store.clearAll();
    notifyListeners();

    if (revokeRemote && current != null && !current.isDemoMode) {
      try {
        await _http.post(
          Uri.parse('$hqBaseUrl/api/v1/mobile/auth/logout'),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer ${current.accessToken}',
          },
          body: jsonEncode({'device_id': current.deviceId}),
        );
      } catch (_) {
        // Local session is already wiped; server token expires automatically.
      }
    }
  }

  /// Handles remote administrative revocation (401 or silent push).
  Future<void> handleRemoteRevocation() async {
    _session = null;
    await _store.clearAll();
    notifyListeners();
  }
}
