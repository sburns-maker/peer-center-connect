import '../models/auth_models.dart';
import '../models/call_models.dart';
import '../models/directory_models.dart';
import '../models/voicemail_models.dart';

/// Disposable demonstration dataset representing United Way of the Southern Alleghenies:
/// - 2 office locations (Johnstown Main & Somerset Office)
/// - 14 staff users (extensions 101-114)
/// - 13 DIDs (RFC 2606 555-01xx test numbers; never real production DIDs)
/// - 6 mobile softphone users + existing Yealink desk phones
/// - Shared ring-group routing (200 Main Reception, 201 Donor Services, 202 Helpline)
class PilotDemoData {
  static const tenantId = 'uwsa-pilot';

  static const Tenant unitedWayTenant = Tenant(
    id: tenantId,
    name: 'United Way of the Southern Alleghenies (Pilot)',
    slug: 'uwsa-pilot',
    messagingEnabled: false,
    locations: [
      OfficeLocation(
        id: 'loc-johnstown',
        name: 'Johnstown Main Office',
        address: '422 Main St, Johnstown, PA (Pilot)',
        mainDid: '+18145550100',
      ),
      OfficeLocation(
        id: 'loc-somerset',
        name: 'Somerset Regional Office',
        address: '132 W Main St, Somerset, PA (Pilot)',
        mainDid: '+18145550110',
      ),
    ],
  );

  static AuthSession createDemoSession({
    required String deviceId,
    UserRole role = UserRole.member,
  }) {
    return AuthSession(
      accessToken: 'demo-access-token-$tenantId',
      refreshToken: 'demo-refresh-token-$tenantId',
      deviceId: deviceId,
      expiresAt: DateTime.now().add(const Duration(days: 7)),
      tenant: unitedWayTenant,
      user: UserProfile(
        id: 'staff-101',
        name: role == UserRole.admin ? 'Karen Miller (Admin)' : 'Karen Miller',
        email: 'karen.miller@uwsa-pilot.example.org',
        role: role,
        extension: '101',
        businessNumber: '+18145550101',
        callerIdName: 'United Way Southern Alleghenies',
        department: 'Executive & Community Impact',
        officeLocationId: 'loc-johnstown',
        softphoneEnabled: true,
        authorizedLines: const [
          AuthorizedLine(
            id: 'line-direct',
            label: 'Direct Line',
            number: '+18145550101',
            callerIdName: 'United Way Southern Alleghenies',
            officeLocationId: 'loc-johnstown',
          ),
          AuthorizedLine(
            id: 'line-johnstown',
            label: 'Johnstown Main',
            number: '+18145550100',
            callerIdName: 'United Way Johnstown',
            officeLocationId: 'loc-johnstown',
          ),
          AuthorizedLine(
            id: 'line-somerset',
            label: 'Somerset Office',
            number: '+18145550110',
            callerIdName: 'United Way Somerset',
            officeLocationId: 'loc-somerset',
          ),
        ],
      ),
      wazo: const WazoProvisioningConfig(
        apiBaseUrl: 'https://pilot-wazo.peercenterhq.example',
        wazoAuthToken: 'demo-wazo-token',
        sipDomain: 'pilot-sip.peercenterhq.example',
        sipPort: 5061,
        sipTransport: 'tls',
        sipUsername: 'uwsa_ext101_mobile',
        sipPassword: 'demo-ephemeral-secret',
        stunServers: ['stun:stun.telnyx.com:3478'],
      ),
      isDemoMode: true,
    );
  }

  /// 14 staff users across 2 offices, 13 DIDs (1 shared), 6 mobile softphones.
  static List<StaffMember> staffDirectory() => const [
        StaffMember(
          id: 'staff-101',
          tenantId: tenantId,
          name: 'Karen Miller',
          extension: '101',
          directDid: '+18145550101',
          department: 'Executive',
          officeName: 'Johnstown Main',
          availability: StaffAvailability.available,
          hasMobileSoftphone: true,
          hasDeskPhone: true,
          isFavorite: true,
        ),
        StaffMember(
          id: 'staff-102',
          tenantId: tenantId,
          name: 'David Kowalski',
          extension: '102',
          directDid: '+18145550102',
          department: 'Community Impact',
          officeName: 'Johnstown Main',
          availability: StaffAvailability.onCall,
          hasMobileSoftphone: true,
          hasDeskPhone: true,
          isFavorite: true,
        ),
        StaffMember(
          id: 'staff-103',
          tenantId: tenantId,
          name: 'Rachel Alvarez',
          extension: '103',
          directDid: '+18145550103',
          department: 'Donor Relations',
          officeName: 'Johnstown Main',
          availability: StaffAvailability.available,
          hasMobileSoftphone: true,
          hasDeskPhone: true,
          isFavorite: true,
        ),
        StaffMember(
          id: 'staff-104',
          tenantId: tenantId,
          name: 'Marcus Bennett',
          extension: '104',
          directDid: '+18145550104',
          department: 'Finance & Grants',
          officeName: 'Johnstown Main',
          availability: StaffAvailability.busy,
          hasMobileSoftphone: false,
          hasDeskPhone: true,
        ),
        StaffMember(
          id: 'staff-105',
          tenantId: tenantId,
          name: 'Emily Chen',
          extension: '105',
          directDid: '+18145550105',
          department: 'Early Childhood Initiative',
          officeName: 'Johnstown Main',
          availability: StaffAvailability.available,
          hasMobileSoftphone: true,
          hasDeskPhone: true,
        ),
        StaffMember(
          id: 'staff-106',
          tenantId: tenantId,
          name: 'Thomas Gallagher',
          extension: '106',
          directDid: '+18145550106',
          department: 'Operations & IT',
          officeName: 'Johnstown Main',
          availability: StaffAvailability.available,
          hasMobileSoftphone: true,
          hasDeskPhone: true,
        ),
        StaffMember(
          id: 'staff-107',
          tenantId: tenantId,
          name: 'Patricia Zimmerman',
          extension: '107',
          directDid: '+18145550107',
          department: 'Reception',
          officeName: 'Johnstown Main',
          availability: StaffAvailability.available,
          hasMobileSoftphone: false,
          hasDeskPhone: true,
        ),
        StaffMember(
          id: 'staff-108',
          tenantId: tenantId,
          name: 'Hannah Shaffer',
          extension: '108',
          directDid: '+18145550108',
          department: 'Volunteer Engagement',
          officeName: 'Johnstown Main',
          availability: StaffAvailability.offline,
          hasMobileSoftphone: false,
          hasDeskPhone: true,
        ),
        StaffMember(
          id: 'staff-109',
          tenantId: tenantId,
          name: 'Samuel Brooks',
          extension: '109',
          directDid: '+18145550109',
          department: 'Regional Outreach',
          officeName: 'Somerset Regional',
          availability: StaffAvailability.available,
          hasMobileSoftphone: true,
          hasDeskPhone: true,
          isFavorite: true,
        ),
        StaffMember(
          id: 'staff-110',
          tenantId: tenantId,
          name: 'Linda Yoder',
          extension: '110',
          directDid: '+18145550111',
          department: 'Somerset Operations',
          officeName: 'Somerset Regional',
          availability: StaffAvailability.available,
          hasMobileSoftphone: false,
          hasDeskPhone: true,
        ),
        StaffMember(
          id: 'staff-111',
          tenantId: tenantId,
          name: 'Gregory Novak',
          extension: '111',
          directDid: '+18145550112',
          department: 'Campaigns',
          officeName: 'Somerset Regional',
          availability: StaffAvailability.onCall,
          hasMobileSoftphone: false,
          hasDeskPhone: true,
        ),
        StaffMember(
          id: 'staff-112',
          tenantId: tenantId,
          name: 'Olivia Jenkins',
          extension: '112',
          directDid: '+18145550113',
          department: 'Case Navigation',
          officeName: 'Somerset Regional',
          availability: StaffAvailability.available,
          hasMobileSoftphone: false,
          hasDeskPhone: true,
        ),
        StaffMember(
          id: 'staff-113',
          tenantId: tenantId,
          name: 'Nathaniel Reed',
          extension: '113',
          directDid: null, // Shares Somerset main DID +18145550110
          department: 'Intern / Support',
          officeName: 'Somerset Regional',
          availability: StaffAvailability.offline,
          hasMobileSoftphone: false,
          hasDeskPhone: true,
        ),
        StaffMember(
          id: 'staff-114',
          tenantId: tenantId,
          name: 'Main Reception Ring Group',
          extension: '200',
          directDid: '+18145550100',
          department: 'Shared Routing',
          officeName: 'All Offices',
          availability: StaffAvailability.available,
          hasMobileSoftphone: false,
          hasDeskPhone: true,
        ),
      ];

  static List<CallHistoryItem> initialCallHistory() {
    final now = DateTime.now();
    return [
      CallHistoryItem(
        id: 'cdr-1',
        tenantId: tenantId,
        remoteNumber: '+18145550142',
        remoteName: 'Cambria County Foundation',
        direction: CallDirection.incoming,
        outcome: CallOutcome.answered,
        timestamp: now.subtract(const Duration(minutes: 24)),
        duration: const Duration(minutes: 4, seconds: 18),
        lineLabel: 'Main +18145550100',
      ),
      CallHistoryItem(
        id: 'cdr-2',
        tenantId: tenantId,
        remoteNumber: '102',
        remoteName: 'David Kowalski',
        direction: CallDirection.outgoing,
        outcome: CallOutcome.answered,
        timestamp: now.subtract(const Duration(hours: 1, minutes: 12)),
        duration: const Duration(minutes: 2, seconds: 45),
        lineLabel: 'Ext 101',
      ),
      CallHistoryItem(
        id: 'cdr-3',
        tenantId: tenantId,
        remoteNumber: '+18145550188',
        remoteName: 'Somerset Clinic Partner',
        direction: CallDirection.incoming,
        outcome: CallOutcome.missed,
        timestamp: now.subtract(const Duration(hours: 3, minutes: 5)),
        duration: Duration.zero,
        lineLabel: 'Direct +18145550101',
      ),
    ];
  }

  static List<VoicemailMessage> initialVoicemails() {
    final now = DateTime.now();
    return [
      VoicemailMessage(
        id: 'vm-1',
        tenantId: tenantId,
        callerName: 'Somerset Clinic Partner',
        callerNumber: '+18145550188',
        receivedAt: now.subtract(const Duration(hours: 3, minutes: 4)),
        duration: const Duration(seconds: 38),
        isRead: false,
      ),
      VoicemailMessage(
        id: 'vm-2',
        tenantId: tenantId,
        callerName: 'Rachel Alvarez',
        callerNumber: '103',
        receivedAt: now.subtract(const Duration(days: 1, hours: 2)),
        duration: const Duration(seconds: 19),
        isRead: true,
      ),
    ];
  }

  static List<RegisteredDevice> demoRegisteredDevices() => [
        RegisteredDevice(
          deviceId: 'ios-karen-iphone15',
          userName: 'Karen Miller',
          extension: '101',
          platform: 'iOS 18.2 (CallKit)',
          lastSeen: DateTime.now().subtract(const Duration(minutes: 2)),
          online: true,
        ),
        RegisteredDevice(
          deviceId: 'and-david-pixel7',
          userName: 'David Kowalski',
          extension: '102',
          platform: 'Android 14 (Telecom)',
          lastSeen: DateTime.now().subtract(const Duration(minutes: 5)),
          online: true,
        ),
        RegisteredDevice(
          deviceId: 'and-samuel-moto-g',
          userName: 'Samuel Brooks',
          extension: '109',
          platform: 'Android 10 (Telecom)',
          lastSeen: DateTime.now().subtract(const Duration(hours: 1)),
          online: false,
        ),
      ];
}
