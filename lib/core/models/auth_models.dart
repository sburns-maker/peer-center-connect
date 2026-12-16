enum UserRole { member, admin }

class OfficeLocation {
  final String id;
  final String name;
  final String address;
  final String mainDid;

  const OfficeLocation({
    required this.id,
    required this.name,
    required this.address,
    required this.mainDid,
  });

  factory OfficeLocation.fromJson(Map<String, dynamic> json) => OfficeLocation(
        id: json['id'] as String,
        name: json['name'] as String,
        address: json['address'] as String,
        mainDid: json['main_did'] as String,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'address': address,
        'main_did': mainDid,
      };
}

class Tenant {
  final String id;
  final String name;
  final String slug;
  final bool messagingEnabled;
  final List<OfficeLocation> locations;

  const Tenant({
    required this.id,
    required this.name,
    required this.slug,
    this.messagingEnabled = false,
    this.locations = const [],
  });

  factory Tenant.fromJson(Map<String, dynamic> json) => Tenant(
        id: json['id'] as String,
        name: json['name'] as String,
        slug: json['slug'] as String,
        messagingEnabled: json['messaging_enabled'] as bool? ?? false,
        locations: (json['locations'] as List<dynamic>? ?? [])
            .map((e) => OfficeLocation.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'slug': slug,
        'messaging_enabled': messagingEnabled,
        'locations': locations.map((e) => e.toJson()).toList(),
      };
}

class UserProfile {
  final String id;
  final String name;
  final String email;
  final UserRole role;
  final String extension;
  final String businessNumber;
  final String callerIdName;
  final String department;
  final String officeLocationId;
  final bool softphoneEnabled;

  const UserProfile({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.extension,
    required this.businessNumber,
    required this.callerIdName,
    required this.department,
    required this.officeLocationId,
    required this.softphoneEnabled,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        id: json['id'] as String,
        name: json['name'] as String,
        email: json['email'] as String,
        role: (json['role'] as String?) == 'admin'
            ? UserRole.admin
            : UserRole.member,
        extension: json['extension'] as String,
        businessNumber: json['business_number'] as String,
        callerIdName: json['caller_id_name'] as String,
        department: json['department'] as String? ?? 'Staff',
        officeLocationId: json['office_location_id'] as String? ?? '',
        softphoneEnabled: json['softphone_enabled'] as bool? ?? true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'role': role.name,
        'extension': extension,
        'business_number': businessNumber,
        'caller_id_name': callerIdName,
        'department': department,
        'office_location_id': officeLocationId,
        'softphone_enabled': softphoneEnabled,
      };
}

class WazoProvisioningConfig {
  final String apiBaseUrl;
  final String wazoAuthToken;
  final String sipDomain;
  final int sipPort;
  final String sipTransport;
  final String sipUsername;
  final String sipPassword;
  final List<String> stunServers;

  const WazoProvisioningConfig({
    required this.apiBaseUrl,
    required this.wazoAuthToken,
    required this.sipDomain,
    this.sipPort = 5061,
    this.sipTransport = 'tls',
    required this.sipUsername,
    required this.sipPassword,
    this.stunServers = const [],
  });

  factory WazoProvisioningConfig.fromJson(Map<String, dynamic> json) =>
      WazoProvisioningConfig(
        apiBaseUrl: json['api_base_url'] as String,
        wazoAuthToken: json['wazo_auth_token'] as String,
        sipDomain: json['sip_domain'] as String,
        sipPort: json['sip_port'] as int? ?? 5061,
        sipTransport: json['sip_transport'] as String? ?? 'tls',
        sipUsername: json['sip_username'] as String,
        sipPassword: json['sip_password'] as String,
        stunServers: (json['stun_servers'] as List<dynamic>? ?? [])
            .map((e) => e.toString())
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'api_base_url': apiBaseUrl,
        'wazo_auth_token': wazoAuthToken,
        'sip_domain': sipDomain,
        'sip_port': sipPort,
        'sip_transport': sipTransport,
        'sip_username': sipUsername,
        'sip_password': sipPassword,
        'stun_servers': stunServers,
      };
}

class AuthSession {
  final String accessToken;
  final String refreshToken;
  final String deviceId;
  final DateTime expiresAt;
  final Tenant tenant;
  final UserProfile user;
  final WazoProvisioningConfig wazo;
  final bool isDemoMode;

  const AuthSession({
    required this.accessToken,
    required this.refreshToken,
    required this.deviceId,
    required this.expiresAt,
    required this.tenant,
    required this.user,
    required this.wazo,
    this.isDemoMode = false,
  });

  bool get isExpired => DateTime.now().isAfter(expiresAt);

  factory AuthSession.fromJson(Map<String, dynamic> json) => AuthSession(
        accessToken: json['access_token'] as String,
        refreshToken: json['refresh_token'] as String,
        deviceId: json['device_id'] as String,
        expiresAt: DateTime.parse(json['expires_at'] as String),
        tenant: Tenant.fromJson(json['tenant'] as Map<String, dynamic>),
        user: UserProfile.fromJson(json['user'] as Map<String, dynamic>),
        wazo: WazoProvisioningConfig.fromJson(
            json['wazo'] as Map<String, dynamic>),
        isDemoMode: json['is_demo_mode'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'access_token': accessToken,
        'refresh_token': refreshToken,
        'device_id': deviceId,
        'expires_at': expiresAt.toIso8601String(),
        'tenant': tenant.toJson(),
        'user': user.toJson(),
        'wazo': wazo.toJson(),
        'is_demo_mode': isDemoMode,
      };
}

class RegisteredDevice {
  final String deviceId;
  final String userName;
  final String extension;
  final String platform;
  final DateTime lastSeen;
  final bool online;

  const RegisteredDevice({
    required this.deviceId,
    required this.userName,
    required this.extension,
    required this.platform,
    required this.lastSeen,
    required this.online,
  });
}
