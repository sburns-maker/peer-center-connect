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

class BluetoothDeviceItem {
  final String id;
  final String name;
  final bool isActive;

  const BluetoothDeviceItem({
    required this.id,
    required this.name,
    this.isActive = false,
  });

  factory BluetoothDeviceItem.fromMap(Map<dynamic, dynamic> map) =>
      BluetoothDeviceItem(
        id: map['id']?.toString() ?? '',
        name: map['name']?.toString() ?? 'Bluetooth Audio',
        isActive: map['isActive'] as bool? ?? false,
      );
}

class ActiveCall {
  final String callId;
  final String remoteNumber;
  final String remoteName;
  final String businessCallerId;
  final CallDirection direction;
  final CallState state;
  final DateTime startedAt;
  final DateTime? connectedAt;
  final bool isMuted;
  final AudioRoute audioRoute;
  final String? bluetoothDeviceName;

  const ActiveCall({
    required this.callId,
    required this.remoteNumber,
    required this.remoteName,
    required this.businessCallerId,
    required this.direction,
    required this.state,
    required this.startedAt,
    this.connectedAt,
    this.isMuted = false,
    this.audioRoute = AudioRoute.earpiece,
    this.bluetoothDeviceName,
  });

  ActiveCall copyWith({
    CallState? state,
    DateTime? connectedAt,
    bool? isMuted,
    AudioRoute? audioRoute,
    String? remoteName,
    String? bluetoothDeviceName,
  }) {
    return ActiveCall(
      callId: callId,
      remoteNumber: remoteNumber,
      remoteName: remoteName ?? this.remoteName,
      businessCallerId: businessCallerId,
      direction: direction,
      state: state ?? this.state,
      startedAt: startedAt,
      connectedAt: connectedAt ?? this.connectedAt,
      isMuted: isMuted ?? this.isMuted,
      audioRoute: audioRoute ?? this.audioRoute,
      bluetoothDeviceName: bluetoothDeviceName ?? this.bluetoothDeviceName,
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
