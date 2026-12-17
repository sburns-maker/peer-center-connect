import 'dart:convert';
import 'package:http/http.dart' as http;
import '../models/auth_models.dart';
import '../models/call_models.dart';
import '../models/directory_models.dart';
import '../models/voicemail_models.dart';
import 'pilot_demo_data.dart';

/// Client for Peer Center HQ & Wazo REST APIs (wazo-dird, wazo-calld, wazo-call-logd, wazo-confd).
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

  Future<List<CallHistoryItem>> fetchCallHistory(AuthSession session) async {
    if (session.isDemoMode) {
      return PilotDemoData.initialCallHistory()
          .where((c) => c.tenantId == session.tenant.id)
          .toList();
    }

    final uri =
        Uri.parse('${session.wazo.apiBaseUrl}/api/call-logd/1.0/users/me/cdr');
    final res = await _http.get(uri, headers: _wazoHeaders(session));
    if (res.statusCode != 200) {
      throw Exception('Call history fetch failed: HTTP ${res.statusCode}');
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final items = body['items'] as List<dynamic>? ?? [];
    return items.map((e) {
      final m = e as Map<String, dynamic>;
      final dirStr = (m['call_direction'] as String? ?? 'outbound').toLowerCase();
      final isIncoming = dirStr == 'inbound';
      final answered = m['answered'] as bool? ?? false;
      final durationSec = (m['duration'] as num?)?.toInt() ?? 0;
      return CallHistoryItem(
        id: m['id'].toString(),
        tenantId: session.tenant.id,
        remoteNumber: (isIncoming
                ? m['source_extension']
                : m['destination_extension'])
            ?.toString() ??
            'Unknown',
        remoteName: (isIncoming ? m['source_name'] : m['destination_name'])
                ?.toString() ??
            'Unknown',
        direction: isIncoming ? CallDirection.incoming : CallDirection.outgoing,
        outcome: answered
            ? CallOutcome.answered
            : (isIncoming ? CallOutcome.missed : CallOutcome.failed),
        timestamp: DateTime.tryParse(m['start']?.toString() ?? '') ??
            DateTime.now(),
        duration: Duration(seconds: durationSec),
        lineLabel: session.user.businessNumber,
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
        final msgId = msg['id'].toString();
        messages.add(
          VoicemailMessage(
            id: msgId,
            tenantId: session.tenant.id,
            callerName: msg['caller_id_name'] as String? ?? 'Unknown Caller',
            callerNumber: msg['caller_id_num'] as String? ?? 'Unknown',
            receivedAt: DateTime.fromMillisecondsSinceEpoch(
                ((msg['timestamp'] as num?)?.toInt() ?? 0) * 1000),
            duration: Duration(seconds: (msg['duration'] as num?)?.toInt() ?? 0),
            isRead: folderType != 'new',
            audioUrl: voicemailRecordingUrl(session, msgId),
          ),
        );
      }
    }
    return messages;
  }

  String voicemailRecordingUrl(AuthSession session, String messageId) =>
      '${session.wazo.apiBaseUrl}/api/calld/1.0/users/me/voicemails/messages/$messageId/recording';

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

  Future<void> updatePresence(
      AuthSession session, UserPresence presence) async {
    if (session.isDemoMode) return;
    final state = switch (presence) {
      UserPresence.available => 'available',
      UserPresence.away => 'away',
      UserPresence.dnd => 'dnd',
    };
    final uri = Uri.parse(
        '${session.wazo.apiBaseUrl}/api/chatd/1.0/users/me/presences');
    await _http.put(
      uri,
      headers: _wazoHeaders(session),
      body: jsonEncode({'state': state}),
    );
  }

  Future<void> updateCallForwarding(
      AuthSession session, CallForwardingConfig config) async {
    if (session.isDemoMode) return;
    final uri = Uri.parse(
        '${session.wazo.apiBaseUrl}/api/confd/1.1/users/me/forwards/unconditional');
    await _http.put(
      uri,
      headers: _wazoHeaders(session),
      body: jsonEncode({
        'enabled': config.enabled,
        'destination': config.destination,
      }),
    );
  }

  Future<void> registerPushToken(
    AuthSession session, {
    required String token,
    required String platform,
  }) async {
    if (session.isDemoMode) return;
    final uri = Uri.parse(
        '${session.wazo.apiBaseUrl}/api/auth/0.1/users/me/external/mobile');
    final body = <String, dynamic>{
      'token': token,
      if (platform == 'ios') 'apns_voip_token': token,
    };
    final res = await _http.post(
      uri,
      headers: _wazoHeaders(session),
      body: jsonEncode(body),
    );
    if (res.statusCode >= 400) {
      throw Exception('Wazo push token registration failed: HTTP ${res.statusCode}');
    }
  }

  Future<void> unregisterPushToken(AuthSession session) async {
    if (session.isDemoMode) return;
    final uri = Uri.parse(
        '${session.wazo.apiBaseUrl}/api/auth/0.1/users/me/external/mobile');
    final res = await _http.delete(uri, headers: _wazoHeaders(session));
    if (res.statusCode >= 400 && res.statusCode != 404) {
      throw Exception('Wazo push token deletion failed: HTTP ${res.statusCode}');
    }
  }
}
