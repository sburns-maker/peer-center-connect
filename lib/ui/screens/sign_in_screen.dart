import 'package:flutter/material.dart';
import '../../core/models/auth_models.dart';
import '../../core/services/auth_service.dart';
import '../../core/theme/app_theme.dart';

class SignInScreen extends StatefulWidget {
  final AuthService authService;

  const SignInScreen({super.key, required this.authService});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _inviteController = TextEditingController();
  late final TextEditingController _serverController;
  bool _isInviteMode = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _serverController = TextEditingController(text: widget.authService.hqBaseUrl);
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _inviteController.dispose();
    _serverController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _errorMessage = null);
    widget.authService.setHqBaseUrl(_serverController.text);
    try {
      if (_isInviteMode) {
        await widget.authService.acceptInvitation(
          inviteToken: _inviteController.text,
        );
      } else {
        await widget.authService.signInWithCredentials(
          email: _emailController.text,
          password: _passwordController.text,
        );
      }
    } catch (e) {
      setState(() => _errorMessage = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final loading = widget.authService.isLoading;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [AppTheme.primaryBlue, AppTheme.primaryTeal],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Icon(
                      Icons.phone_in_talk_rounded,
                      color: Colors.white,
                      size: 34,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'Peer Center Connect',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Sign in with your Peer Center HQ account. Your extension and business number are provisioned automatically.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                  ),
                  const SizedBox(height: 24),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment(
                        value: false,
                        label: Text('HQ Sign In'),
                        icon: Icon(Icons.lock_outline),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text('Org Invite'),
                        icon: Icon(Icons.mark_email_read_outlined),
                      ),
                    ],
                    selected: {_isInviteMode},
                    onSelectionChanged: (val) =>
                        setState(() => _isInviteMode = val.first),
                  ),
                  const SizedBox(height: 20),
                  if (!_isInviteMode) ...[
                    TextField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(
                        labelText: 'Work Email',
                        hintText: 'name@organization.org',
                        prefixIcon: Icon(Icons.email_outlined),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: _passwordController,
                      obscureText: true,
                      decoration: const InputDecoration(
                        labelText: 'Password',
                        prefixIcon: Icon(Icons.key_outlined),
                      ),
                    ),
                  ] else ...[
                    TextField(
                      controller: _inviteController,
                      decoration: const InputDecoration(
                        labelText: 'Organization Invitation Code',
                        hintText: 'Enter invite token from Peer Center HQ',
                        prefixIcon: Icon(Icons.vpn_key_outlined),
                      ),
                    ),
                  ],
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Theme.of(context).colorScheme.errorContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _errorMessage!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  ElevatedButton(
                    onPressed: loading ? null : _submit,
                    child: loading
                        ? const SizedBox(
                            height: 20,
                            width: 20,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white),
                          )
                        : Text(_isInviteMode ? 'Accept Invitation' : 'Sign In'),
                  ),
                  const SizedBox(height: 12),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    title: Text(
                      'Staging / Test Server URL',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    children: [
                      TextField(
                        controller: _serverController,
                        keyboardType: TextInputType.url,
                        decoration: const InputDecoration(
                          labelText: 'Peer Center HQ URL',
                          hintText: 'https://peercenterhq.com',
                          prefixIcon: Icon(Icons.dns_outlined),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Divider(),
                  const SizedBox(height: 16),
                  Text(
                    'Disposable Pilot Sandbox',
                    style: Theme.of(context).textTheme.labelLarge,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: loading
                        ? null
                        : () => widget.authService.enterUnitedWayPilotDemo(
                              role: UserRole.member,
                            ),
                    icon: const Icon(Icons.volunteer_activism_outlined),
                    label: const Text('United Way Pilot Demo (Staff)'),
                  ),
                  const SizedBox(height: 8),
                  TextButton.icon(
                    onPressed: loading
                        ? null
                        : () => widget.authService.enterUnitedWayPilotDemo(
                              role: UserRole.admin,
                            ),
                    icon: const Icon(Icons.admin_panel_settings_outlined),
                    label: const Text('United Way Pilot Demo (Org Admin)'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
