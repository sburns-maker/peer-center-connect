enum SipRegistrationState {
  unregistered,
  registering,
  registered,
  error,
  reconnecting,
}

enum CallDirection { incoming, outgoing }

enum CallState {
  idle,
  ringing,
  dialing,
  connecting,
  active,
  held,
  ended,
}

enum AudioRoute { earpiece, speaker, bluetooth }

class ActiveCall {
  final String callId;
  final String remoteNumber;
  final String remoteName;
  final String businessCallerId;
  final CallDirection direction;
  final CallState state;
  final DateTime startedAt;
  final bool isMuted;
  final AudioRoute audioRoute;

  const ActiveCall({
    required this.callId,
    required this.remoteNumber,
    required this.remoteName,
    required this.businessCallerId,
    required this.direction,
    required this.state,
    required this.startedAt,
    this.isMuted = false,
    this.audioRoute = AudioRoute.earpiece,
  });

  ActiveCall copyWith({
    CallState? state,
    bool? isMuted,
    AudioRoute? audioRoute,
    String? remoteName,
  }) {
    return ActiveCall(
      callId: callId,
      remoteNumber: remoteNumber,
      remoteName: remoteName ?? this.remoteName,
      businessCallerId: businessCallerId,
      direction: direction,
      state: state ?? this.state,
      startedAt: startedAt,
      isMuted: isMuted ?? this.isMuted,
      audioRoute: audioRoute ?? this.audioRoute,
    );
  }
}

enum CallOutcome { answered, missed, declined, failed }

class CallHistoryItem {
  final String id;
  final String tenantId;
  final String remoteNumber;
  final String remoteName;
  final CallDirection direction;
  final CallOutcome outcome;
  final DateTime timestamp;
  final Duration duration;
  final String? lineLabel;

  const CallHistoryItem({
    required this.id,
    required this.tenantId,
    required this.remoteNumber,
    required this.remoteName,
    required this.direction,
    required this.outcome,
    required this.timestamp,
    required this.duration,
    this.lineLabel,
  });
}
