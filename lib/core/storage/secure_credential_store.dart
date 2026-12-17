import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/auth_models.dart';

abstract class SecureCredentialStore {
  Future<void> saveSession(AuthSession session);
  Future<AuthSession?> loadSession();
  Future<void> clearAll();
  Future<String> getOrCreateDeviceId();
}

/// Production implementation backed by iOS Keychain and Android EncryptedSharedPreferences.
class PlatformSecureCredentialStore implements SecureCredentialStore {
  static const _sessionKey = 'pcc_auth_session_v1';
  static const _deviceIdKey = 'pcc_device_id_v1';

  final FlutterSecureStorage _storage;

  PlatformSecureCredentialStore({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
            );

  @override
  Future<void> saveSession(AuthSession session) async {
    await _storage.write(
      key: _sessionKey,
      value: jsonEncode(session.toJson()),
    );
  }

  @override
  Future<AuthSession?> loadSession() async {
    final raw = await _storage.read(key: _sessionKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      return AuthSession.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      await _storage.delete(key: _sessionKey);
      return null;
    }
  }

  @override
  Future<void> clearAll() async {
    await _storage.delete(key: _sessionKey);
  }

  @override
  Future<String> getOrCreateDeviceId() async {
    final existing = await _storage.read(key: _deviceIdKey);
    if (existing != null && existing.isNotEmpty) return existing;
    final generated = 'pcc-dev-${DateTime.now().microsecondsSinceEpoch}';
    await _storage.write(key: _deviceIdKey, value: generated);
    return generated;
  }
}

/// Deterministic in-memory store for automated unit/widget tests.
class InMemoryCredentialStore implements SecureCredentialStore {
  AuthSession? _session;
  final String _deviceId = 'test-device-001';

  @override
  Future<void> saveSession(AuthSession session) async {
    _session = session;
  }

  @override
  Future<AuthSession?> loadSession() async => _session;

  @override
  Future<void> clearAll() async {
    _session = null;
  }

  @override
  Future<String> getOrCreateDeviceId() async => _deviceId;
}
