import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../core/providers.dart';
import '../../../core/utils/app_theme.dart';

/// The device that wants a session. A phone/browser approves the public code;
/// only this screen owns the secret needed to collect the one-time token.
class DeviceLoginScreen extends ConsumerStatefulWidget {
  const DeviceLoginScreen({super.key});

  @override
  ConsumerState<DeviceLoginScreen> createState() => _DeviceLoginScreenState();
}

class _DeviceLoginScreenState extends ConsumerState<DeviceLoginScreen> {
  Timer? _timer;
  String? _code;
  String? _secret;
  String? _url;
  String? _error;
  bool _busy = true;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    _timer?.cancel();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final response =
          await ref.read(apiClientProvider).post('/db/device-auth/start');
      if (!mounted) return;
      setState(() {
        _code = '${response.data['deviceCode']}';
        _secret = '${response.data['deviceSecret']}';
        _url = '${response.data['verificationUrl']}';
        _busy = false;
      });
      _timer = Timer.periodic(const Duration(seconds: 2), (_) => _poll());
    } catch (_) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'Could not start device login. Please try again.';
        });
      }
    }
  }

  Future<void> _poll() async {
    if (_busy || _code == null || _secret == null) return;
    try {
      final response = await ref.read(apiClientProvider).post(
        '/db/device-auth/poll',
        data: {'deviceCode': _code, 'deviceSecret': _secret},
      );
      final data = Map<String, dynamic>.from(response.data);
      if (data['status'] == 'pending') return;
      if (data['status'] != 'approved') {
        _timer?.cancel();
        if (mounted) setState(() => _error = 'This code expired. Start again.');
        return;
      }

      _timer?.cancel();
      setState(() => _busy = true);
      await ref
          .read(authServiceProvider)
          .verifyDeviceToken('${data['customToken']}');
      await ref.read(apiClientProvider).post('/db/login');
      if (mounted) context.go('/home');
    } catch (_) {
      _timer?.cancel();
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'The device was approved, but sign-in failed. Start again.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sign in with another device')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    children: [
                      const Text(
                        'Scan to approve this device',
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Use a device where you can sign in. The code expires in 10 minutes.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppTheme.textSecondary),
                      ),
                      const SizedBox(height: 24),
                      if (_url != null)
                        Container(
                          color: Colors.white,
                          padding: const EdgeInsets.all(12),
                          child: QrImageView(data: _url!, size: 210),
                        )
                      else if (_busy)
                        const SizedBox(
                          height: 210,
                          child: Center(child: CircularProgressIndicator()),
                        ),
                      if (_code != null) ...[
                        const SizedBox(height: 20),
                        SelectableText(
                          _code!,
                          style: const TextStyle(
                            fontSize: 30,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 5,
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Or visit ${Uri.parse(_url!).origin}/device on the other device and enter this code.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              fontSize: 13, color: AppTheme.textSecondary),
                        ),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: _url!));
                            if (mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Approval link copied')),
                              );
                            }
                          },
                          icon: const Icon(Icons.copy, size: 18),
                          label: const Text('Copy approval link'),
                        ),
                        const SizedBox(height: 8),
                        const Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            SizedBox(width: 10),
                            Text('Waiting for approval…'),
                          ],
                        ),
                      ],
                      if (_error != null) ...[
                        const SizedBox(height: 16),
                        Text(_error!,
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppTheme.errorColor)),
                        TextButton(onPressed: _start, child: const Text('Start again')),
                      ],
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
