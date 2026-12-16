class VoicemailMessage {
  final String id;
  final String tenantId;
  final String callerName;
  final String callerNumber;
  final DateTime receivedAt;
  final Duration duration;
  final bool isRead;
  final String? audioUrl;

  const VoicemailMessage({
    required this.id,
    required this.tenantId,
    required this.callerName,
    required this.callerNumber,
    required this.receivedAt,
    required this.duration,
    this.isRead = false,
    this.audioUrl,
  });

  VoicemailMessage copyWith({bool? isRead}) {
    return VoicemailMessage(
      id: id,
      tenantId: tenantId,
      callerName: callerName,
      callerNumber: callerNumber,
      receivedAt: receivedAt,
      duration: duration,
      isRead: isRead ?? this.isRead,
      audioUrl: audioUrl,
    );
  }
}

class BusinessMessage {
  final String id;
  final String tenantId;
  final String peerNumber;
  final String peerName;
  final String body;
  final bool isOutbound;
  final DateTime timestamp;
  final bool hasMedia;

  const BusinessMessage({
    required this.id,
    required this.tenantId,
    required this.peerNumber,
    required this.peerName,
    required this.body,
    required this.isOutbound,
    required this.timestamp,
    this.hasMedia = false,
  });
}
