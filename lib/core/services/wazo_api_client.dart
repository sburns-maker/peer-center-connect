import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/auth_models.dart';
import '../models/directory_models.dart';
import '../models/voicemail_models.dart';
import 'pilot_demo_data.dart';

/// Client for Peer Center HQ & Wazo REST APIs (wazo-dird, wazo-calld, wazo-call-logd).
/// Enforces tenant isolation by always scoping requests and demo data to session.tenant.id.
class WazoApiClient {
  final http.Client _http;

  WazoApiClient({http.Client? httpClient})
      : _http = httpClient ?? http.Client();

  Map<String, String> _wazoHeaders(AuthSession session) => {
        'Accept': 'application/json',
        'Content-Type': 'application/json',
        'X-Auth-Token': session.wazo.wazoAuthToken,
        'Wazo-Tenant': session.tenant.id,
      };

  Future<List<StaffMember>> fetchDirectory(AuthSession session) async {
    if (session.isDemoMode) {
      return PilotDemoData.staffDirectory()
          .where((s) => s.tenantId == session.tenant.id)
          .toList();
    }

    final uri = Uri.parse(
        '${session.wazo.apiBaseUrl}/api/dird/0.1/directories/lookup/default');
    final res = await _http.get(uri, headers: _wazoHeaders(session));
    if (res.statusCode != 200) {
      throw Exception('Directory lookup failed: HTTP ${res.statusCode}');
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final results = body['results'] as List<dynamic>? ?? [];
    return results.map((item) {
      final map = item as Map<String, dynamic>;
      final colValues = map['column_values'] as List<dynamic>? ?? [];
      final name = colValues.isNotEmpty ? colValues[0].toString() : 'Unknown';
      final ext = colValues.length > 1 ? colValues[1].toString() : '';
      return StaffMember(
        id: ext,
        tenantId: session.tenant.id,
        name: name,
        extension: ext,
        department: 'Staff',
        officeName: session.tenant.name,
        availability: StaffAvailability.available,
      );
    }).toList();
  }

  Future<List<VoicemailMessage>> fetchVoicemails(AuthSession session) async {
    if (session.isDemoMode) {
      return PilotDemoData.initialVoicemails()
          .where((v) => v.tenantId == session.tenant.id)
          .toList();
    }

    final uri =
        Uri.parse('${session.wazo.apiBaseUrl}/api/calld/1.0/users/me/voicemails');
    final res = await _http.get(uri, headers: _wazoHeaders(session));
    if (res.statusCode != 200) {
      throw Exception('Voicemail fetch failed: HTTP ${res.statusCode}');
    }
    final data = jsonDecode(res.body) as Map<String, dynamic>;
    final folders = data['folders'] as List<dynamic>? ?? [];
    final messages = <VoicemailMessage>[];
    for (final folder in folders) {
      final fMap = folder as Map<String, dynamic>;
      final folderType = fMap['type'] as String? ?? '';
      final list = fMap['messages'] as List<dynamic>? ?? [];
      for (final m in list) {
        final msg = m as Map<String, dynamic>;
        messages.add(
          VoicemailMessage(
            id: msg['id'].toString(),
            tenantId: session.tenant.id,
            callerName: msg['caller_id_name'] as String? ?? 'Unknown Caller',
            callerNumber: msg['caller_id_num'] as String? ?? 'Unknown',
            receivedAt: DateTime.fromMillisecondsSinceEpoch(
                ((msg['timestamp'] as num?)?.toInt() ?? 0) * 1000),
            duration: Duration(seconds: (msg['duration'] as num?)?.toInt() ?? 0),
            isRead: folderType != 'new',
          ),
        );
      }
    }
    return messages;
  }

  Future<void> markVoicemailRead(AuthSession session, String messageId) async {
    if (session.isDemoMode) return;
    final uri = Uri.parse(
        '${session.wazo.apiBaseUrl}/api/calld/1.0/users/me/voicemails/messages/$messageId');
    final res = await _http.put(
      uri,
      headers: _wazoHeaders(session),
      body: jsonEncode({'folder_id': 1}),
    );
    if (res.statusCode >= 400) {
      throw Exception('Failed to mark voicemail read: HTTP ${res.statusCode}');
    }
  }

  Future<void> deleteVoicemail(AuthSession session, String messageId) async {
    if (session.isDemoMode) return;
    final uri = Uri.parse(
        '${session.wazo.apiBaseUrl}/api/calld/1.0/users/me/voicemails/messages/$messageId');
    final res = await _http.delete(uri, headers: _wazoHeaders(session));
    if (res.statusCode >= 400) {
      throw Exception('Failed to delete voicemail: HTTP ${res.statusCode}');
    }
  }

  Future<void> registerPushToken(
    AuthSession session, {
    required String token,
    required String platform,
  }) async {
    if (session.isDemoMode) return;
    final uri = Uri.parse(
        '${session.wazo.apiBaseUrl}/api/auth/0.1/users/me/external/mobile');
    await _http.post(
      uri,
      headers: _wazoHeaders(session),
      body: jsonEncode({
        'token': token,
        'apns_voip_token': platform == 'ios' ? token : null,
      }),
    );
  }
}
