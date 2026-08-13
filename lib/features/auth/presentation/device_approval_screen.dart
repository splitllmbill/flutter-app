import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/utils/app_theme.dart';

/// Opened by the QR/link. It authenticates locally if necessary, then approves
/// only the displayed short code; the approving browser never sees the secret.
class DeviceApprovalScreen extends ConsumerStatefulWidget {
  final String deviceCode;

  const DeviceApprovalScreen({super.key, required this.deviceCode});

  @override
  ConsumerState<DeviceApprovalScreen> createState() =>
      _DeviceApprovalScreenState();
}

/// A memorable landing page for people typing the code instead of scanning QR.
class DeviceCodeEntryScreen extends StatefulWidget {
  const DeviceCodeEntryScreen({super.key});

  @override
  State<DeviceCodeEntryScreen> createState() => _DeviceCodeEntryScreenState();
}

class _DeviceCodeEntryScreenState extends State<DeviceCodeEntryScreen> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Enter device code')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Enter the code shown on the device you want to sign in',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _code,
                    textCapitalization: TextCapitalization.characters,
                    maxLength: 8,
                    decoration: const InputDecoration(
                      labelText: '8-character code',
                      prefixIcon: Icon(Icons.password),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: () {
                      final code = _code.text
                          .trim()
                          .toUpperCase()
                          .replaceAll('-', '');
                      if (code.length == 8) {
                        context.push('/device-login/$code');
                      }
                    },
                    child: const Text('Continue'),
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

class _DeviceApprovalScreenState extends ConsumerState<DeviceApprovalScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _approved = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _approve() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final auth = ref.read(authServiceProvider);
      if (!auth.isLoggedIn) {
        if (_email.text.trim().isEmpty || _password.text.isEmpty) {
          throw Exception('Enter your email and password first.');
        }
        await auth.signInWithEmail(
          email: _email.text.trim(),
          password: _password.text,
        );
      }
      await ref.read(apiClientProvider).post(
        '/db/device-auth/approve',
        data: {'deviceCode': widget.deviceCode},
      );
      if (mounted) setState(() => _approved = true);
    } on DioException catch (e) {
      final detail = e.response?.data is Map ? e.response?.data['detail'] : null;
      if (mounted) setState(() => _error = '${detail ?? 'Approval failed'}');
    } catch (e) {
      if (mounted) {
        setState(() => _error = e.toString().replaceFirst('Exception: ', ''));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final signedIn = ref.read(authServiceProvider).isLoggedIn;
    return Scaffold(
      appBar: AppBar(title: const Text('Approve sign-in')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: _approved
                      ? const Column(
                          children: [
                            Icon(Icons.check_circle,
                                size: 64, color: AppTheme.successColor),
                            SizedBox(height: 16),
                            Text('Device approved',
                                style: TextStyle(
                                    fontSize: 22, fontWeight: FontWeight.bold)),
                            SizedBox(height: 8),
                            Text('Return to the other device. You can close this page.'),
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text('Approve this device?',
                                style: TextStyle(
                                    fontSize: 22, fontWeight: FontWeight.bold)),
                            const SizedBox(height: 12),
                            Center(
                              child: SelectableText(widget.deviceCode,
                                  style: const TextStyle(
                                      fontSize: 28,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 4)),
                            ),
                            if (!signedIn) ...[
                              const SizedBox(height: 24),
                              TextField(
                                controller: _email,
                                keyboardType: TextInputType.emailAddress,
                                decoration: const InputDecoration(labelText: 'Email'),
                              ),
                              const SizedBox(height: 12),
                              TextField(
                                controller: _password,
                                obscureText: true,
                                decoration: const InputDecoration(labelText: 'Password'),
                              ),
                            ],
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              Text(_error!,
                                  style: const TextStyle(color: AppTheme.errorColor)),
                            ],
                            const SizedBox(height: 24),
                            ElevatedButton(
                              onPressed: _busy ? null : _approve,
                              child: _busy
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(
                                          strokeWidth: 2, color: Colors.white),
                                    )
                                  : Text(signedIn ? 'Approve' : 'Sign in and approve'),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Only approve if this code matches the device in front of you.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontSize: 12, color: AppTheme.textSecondary),
                            ),
                          ],
                        ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
