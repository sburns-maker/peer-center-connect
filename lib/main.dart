import 'dart:async';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'core/models/call_models.dart';
import 'core/models/directory_models.dart';
import 'core/models/voicemail_models.dart';
import 'core/services/auth_service.dart';
import 'core/services/call_controller.dart';
import 'core/services/pilot_demo_data.dart';
import 'core/services/push_token_service.dart';
import 'core/services/wazo_api_client.dart';
import 'core/sip/sip_engine_bridge.dart';
import 'core/storage/secure_credential_store.dart';
import 'core/theme/app_theme.dart';
import 'ui/screens/active_call_screen.dart';
import 'ui/screens/calls_tab.dart';
import 'ui/screens/contacts_tab.dart';
import 'ui/screens/home_tab.dart';
import 'ui/screens/keypad_tab.dart';
import 'ui/screens/settings_screen.dart';
import 'ui/screens/sign_in_screen.dart';
import 'ui/screens/voicemail_tab.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PeerCenterConnectApp());
}

class PeerCenterConnectApp extends StatefulWidget {
  final AuthService? authService;
  final SipEngineBridge? sipEngine;

  const PeerCenterConnectApp({
    super.key,
    this.authService,
    this.sipEngine,
  });

  @override
  State<PeerCenterConnectApp> createState() => _PeerCenterConnectAppState();
}

class _PeerCenterConnectAppState extends State<PeerCenterConnectApp> {
  static const _themePrefKey = 'pcc_theme_mode';

  late final AuthService _authService;
  late final SipEngineBridge _sipEngine;
  late final CallController _callController;
  late final PushTokenService _pushTokenService;
  final WazoApiClient _wazoClient = WazoApiClient();
  StreamSubscription<void>? _deviceRevokedSub;

  ThemeMode _themeMode = ThemeMode.system;
  int _tabIndex = 0;
  bool _isCallMinimized = false;
  List<StaffMember> _staff = [];
  List<VoicemailMessage> _voicemails = [];
  String? _boundTenantId;

  @override
  void initState() {
    super.initState();
    _authService = widget.authService ??
        AuthService(store: PlatformSecureCredentialStore());
    _sipEngine = widget.sipEngine ?? SessionRoutingSipEngine();
    _callController = CallController(sipEngine: _sipEngine);
    final rawNative = _sipEngine is SessionRoutingSipEngine
        ? _sipEngine.nativeEngine
        : _sipEngine;
    final nativeEngine = rawNative is MethodChannelSipEngine ? rawNative : null;
    _pushTokenService = PushTokenService(
      platformBridge: nativeEngine != null
          ? MethodChannelPushTokenBridge(nativeEngine)
          : null,
      wazoClient: _wazoClient,
      onSessionRevoked: () => unawaited(_authService.handleRemoteRevocation()),
    );
    if (nativeEngine != null) {
      _deviceRevokedSub = nativeEngine.deviceRevokedStream.listen((_) {
        unawaited(_authService.handleRemoteRevocation());
      });
    }
    _callController.addListener(_onCallsChanged);
    _authService.addListener(_onAuthChanged);
    _restoreTheme();
    _authService.restoreSession();
  }

  void _onCallsChanged() {
    if (_callController.activeCalls.isEmpty && _isCallMinimized) {
      _isCallMinimized = false;
    }
  }

  Future<void> _restoreTheme() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_themePrefKey);
      if (saved != null && mounted) {
        setState(() {
          _themeMode = ThemeMode.values.firstWhere(
            (m) => m.name == saved,
            orElse: () => ThemeMode.system,
          );
        });
      }
    } catch (_) {
      // SharedPreferences may not be mocked in unit tests.
    }
  }

  Future<void> _setThemeMode(ThemeMode mode) async {
    setState(() => _themeMode = mode);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_themePrefKey, mode.name);
    } catch (_) {}
  }

  Future<void> _onAuthChanged() async {
    final session = _authService.session;
    if (session == null) {
      _boundTenantId = null;
      _staff = [];
      _voicemails = [];
      _isCallMinimized = false;
      _callController.updateDirectory(const []);
      try {
        await _pushTokenService.bindSession(
          null,
          hqBaseUrl: _authService.hqBaseUrl,
        );
      } catch (_) {}
      await _callController.bindSession(null);
      if (mounted) setState(() {});
      return;
    }

    if (_boundTenantId != session.tenant.id) {
      _boundTenantId = session.tenant.id;
      if (_sipEngine is SessionRoutingSipEngine) {
        _sipEngine.setDemoMode(session.isDemoMode);
      }
      await _callController.bindSession(session);
      unawaited(
        _pushTokenService.bindSession(
          session,
          hqBaseUrl: _authService.hqBaseUrl,
        ),
      );
      if (session.isDemoMode) {
        _staff = PilotDemoData.staffDirectory();
        _voicemails = PilotDemoData.initialVoicemails();
      } else {
        try {
          _staff = await _wazoClient.fetchDirectory(session);
        } catch (_) {
          _staff = [];
        }
        try {
          _voicemails = await _wazoClient.fetchVoicemails(session);
        } catch (_) {
          _voicemails = [];
        }
      }
      _callController.updateDirectory(_staff);
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _authService.removeListener(_onAuthChanged);
    _callController.removeListener(_onCallsChanged);
    _deviceRevokedSub?.cancel();
    _pushTokenService.dispose();
    _callController.dispose();
    _sipEngine.dispose();
    super.dispose();
  }

  Future<void> _handleDial(BuildContext context, String phoneNumber,
      {String? name}) async {
    setState(() => _isCallMinimized = false);
    try {
      await _callController.placeBusinessCall(phoneNumber, displayName: name);
    } on EmergencyNumberException {
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Emergency Calling Limitation'),
          content: const Text(
            'Mobile VoIP 911 calls may not transmit your current GPS location. Please use your phone\'s native cellular dialer to call 911.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('OK'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Peer Center Connect',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: _themeMode,
      home: AnimatedBuilder(
        animation: Listenable.merge([_authService, _callController]),
        builder: (context, _) {
          final session = _authService.session;
          if (session == null || !_authService.isAuthenticated) {
            return SignInScreen(authService: _authService);
          }

          final hasActiveCall = _callController.activeCalls.isNotEmpty;
          if (hasActiveCall && !_isCallMinimized) {
            return ActiveCallScreen(
              callController: _callController,
              isDemoMode: session.isDemoMode,
              onMinimize: () => setState(() => _isCallMinimized = true),
            );
          }

          final unreadVm = _voicemails.where((v) => !v.isRead).length;
          final favorites = _staff.where((s) => s.isFavorite).toList();

          final pages = [
            HomeTab(
              session: session,
              callController: _callController,
              favorites: favorites,
              unreadVoicemails: unreadVm,
              onOpenVoicemail: () => setState(() => _tabIndex = 4),
              onOpenCalls: () => setState(() => _tabIndex = 1),
              onOpenSettings: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => SettingsScreen(
                    session: session,
                    authService: _authService,
                    sipEngine: _sipEngine,
                    themeMode: _themeMode,
                    onThemeChanged: _setThemeMode,
                  ),
                ),
              ),
              onPresenceChanged: (p) {
                _callController.setPresence(p);
                _wazoClient.updatePresence(session, p);
              },
              onPlaceCall: (phoneNumber, name) =>
                  _handleDial(context, phoneNumber, name: name),
            ),
            CallsTab(
              callController: _callController,
              onCall: (phoneNumber, name) =>
                  _handleDial(context, phoneNumber, name: name),
            ),
            KeypadTab(
              session: session,
              callController: _callController,
              onDial: (phoneNumber) => _handleDial(context, phoneNumber),
            ),
            ContactsTab(
              staff: _staff,
              onToggleFavorite: (member) {
                setState(() {
                  _staff = _staff
                      .map((s) => s.id == member.id
                          ? s.copyWith(isFavorite: !s.isFavorite)
                          : s)
                      .toList();
                });
              },
              onCall: (phoneNumber, name) =>
                  _handleDial(context, phoneNumber, name: name),
            ),
            VoicemailTab(
              session: session,
              voicemails: _voicemails,
              onMarkRead: (id) {
                setState(() {
                  _voicemails = _voicemails
                      .map((v) => v.id == id ? v.copyWith(isRead: true) : v)
                      .toList();
                });
                _wazoClient.markVoicemailRead(session, id);
              },
              onDelete: (id) {
                setState(() {
                  _voicemails.removeWhere((v) => v.id == id);
                });
                _wazoClient.deleteVoicemail(session, id);
              },
              onCallback: (phoneNumber, name) =>
                  _handleDial(context, phoneNumber, name: name),
            ),
          ];

          final activeCall = _callController.primaryCall;
          return Scaffold(
            body: Column(
              children: [
                if (session.isDemoMode)
                  Material(
                    color: Colors.amber.shade800,
                    child: const SafeArea(
                      bottom: false,
                      child: SizedBox(
                        width: double.infinity,
                        child: Padding(
                          padding: EdgeInsets.symmetric(
                              horizontal: 12, vertical: 4),
                          child: Text(
                            'DEMO MODE · Simulated Pilot Sandbox (Not Live Telephony)',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                if (hasActiveCall && _isCallMinimized && activeCall != null)
                  _MinimizedCallBanner(
                    call: activeCall,
                    onReturn: () => setState(() => _isCallMinimized = false),
                    onHangup: () =>
                        _callController.hangupCall(activeCall.callId),
                  ),
                Expanded(child: pages[_tabIndex]),
              ],
            ),
            bottomNavigationBar: NavigationBar(
              selectedIndex: _tabIndex,
              onDestinationSelected: (i) => setState(() => _tabIndex = i),
              destinations: [
                const NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Badge(
                    isLabelVisible: _callController.unreadMissedCount > 0,
                    label: Text('${_callController.unreadMissedCount}'),
                    child: const Icon(Icons.call_outlined),
                  ),
                  selectedIcon: const Icon(Icons.call_rounded),
                  label: 'Calls',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.dialpad_outlined),
                  selectedIcon: Icon(Icons.dialpad_rounded),
                  label: 'Keypad',
                ),
                const NavigationDestination(
                  icon: Icon(Icons.contacts_outlined),
                  selectedIcon: Icon(Icons.contacts_rounded),
                  label: 'Contacts',
                ),
                NavigationDestination(
                  icon: Badge(
                    isLabelVisible: unreadVm > 0,
                    label: Text('$unreadVm'),
                    child: const Icon(Icons.voicemail_outlined),
                  ),
                  selectedIcon: const Icon(Icons.voicemail_rounded),
                  label: 'Voicemail',
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _MinimizedCallBanner extends StatelessWidget {
  final ActiveCall call;
  final VoidCallback onReturn;
  final VoidCallback onHangup;

  const _MinimizedCallBanner({
    required this.call,
    required this.onReturn,
    required this.onHangup,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppTheme.primaryTeal,
      child: InkWell(
        onTap: onReturn,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              const Icon(Icons.call, color: Colors.white, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Tap to return to call · ${call.remoteName}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  ),
                ),
              ),
              IconButton(
                visualDensity: VisualDensity.compact,
                tooltip: 'End call',
                onPressed: onHangup,
                icon: const Icon(Icons.call_end, color: Colors.white, size: 18),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
