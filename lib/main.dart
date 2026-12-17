import 'package:flutter/material.dart';
import 'core/models/directory_models.dart';
import 'core/models/voicemail_models.dart';
import 'core/services/auth_service.dart';
import 'core/services/call_controller.dart';
import 'core/services/pilot_demo_data.dart';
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
  late final AuthService _authService;
  late final SipEngineBridge _sipEngine;
  late final CallController _callController;
  final WazoApiClient _wazoClient = WazoApiClient();

  ThemeMode _themeMode = ThemeMode.system;
  int _tabIndex = 0;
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
    _authService.addListener(_onAuthChanged);
    _authService.restoreSession();
  }

  Future<void> _onAuthChanged() async {
    final session = _authService.session;
    if (session == null) {
      _boundTenantId = null;
      _staff = [];
      _voicemails = [];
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
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _authService.removeListener(_onAuthChanged);
    _callController.dispose();
    _sipEngine.dispose();
    super.dispose();
  }

  Future<void> _handleDial(BuildContext context, String number,
      {String? name}) async {
    try {
      await _callController.placeBusinessCall(number, displayName: name);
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

          if (_callController.activeCalls.isNotEmpty) {
            return ActiveCallScreen(callController: _callController);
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
                    themeMode: _themeMode,
                    onThemeChanged: (m) => setState(() => _themeMode = m),
                  ),
                ),
              ),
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
              voicemails: _voicemails,
              onMarkRead: (id) {
                setState(() {
                  _voicemails = _voicemails
                      .map((v) => v.id == id ? v.copyWith(isRead: true) : v)
                      .toList();
                });
              },
              onDelete: (id) {
                setState(() {
                  _voicemails.removeWhere((v) => v.id == id);
                });
              },
              onCallback: (phoneNumber, name) =>
                  _handleDial(context, phoneNumber, name: name),
            ),
          ];

          return Scaffold(
            body: pages[_tabIndex],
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
