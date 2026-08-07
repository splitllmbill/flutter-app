import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/services/registration_service.dart';
import '../../../core/utils/app_theme.dart';

/// Asks for an invite code from someone who is signed in but has no account.
///
/// Google sign-in can only be checked *after* the fact: the redirect leaves no
/// room to ask first, and a returning user is indistinguishable from a new one
/// until the backend says so. Rather than bouncing them back through Google,
/// they finish here with the session they already have.
class CompleteSignupScreen extends ConsumerStatefulWidget {
  const CompleteSignupScreen({super.key});

  @override
  ConsumerState<CompleteSignupScreen> createState() =>
      _CompleteSignupScreenState();
}

class _CompleteSignupScreenState extends ConsumerState<CompleteSignupScreen> {
  final _inviteController = TextEditingController();
  bool _isLoading = false;
  String? _error;
  String? _accepted;

  @override
  void dispose() {
    _inviteController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _inviteController.text.trim();
    if (code.isEmpty) {
      setState(() => _error = 'Enter your invite code');
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final registration = ref.read(registrationServiceProvider);
      final check = await registration.checkInviteCode(code);
      if (!check.valid) {
        setState(() => _error = check.reason ?? 'That invite code is not valid');
        return;
      }
      setState(() => _accepted = check.description);

      final result = await registration.ensureRegistered(inviteCode: code);
      if (!mounted) return;
      if (result.isRegistered) {
        final joinCode = await registration.takePendingJoinCode();
        if (!mounted) return;
        context.go(joinCode.isEmpty ? '/home' : '/join/$joinCode');
        return;
      }
      setState(() => _error = result.message ?? 'Could not finish signing up');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _signOut() async {
    await ref.read(authServiceProvider).signOut();
    if (mounted) context.go('/landing');
  }

  @override
  Widget build(BuildContext context) {
    final email = ref.read(authServiceProvider).currentUser?.email ?? '';

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(Icons.key_rounded,
                      size: 56, color: AppTheme.primaryColor),
                  const SizedBox(height: 20),
                  const Text(
                    'One last step',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    email.isEmpty
                        ? 'SplitLLM is invite-only. Enter the code you were given to finish setting up your account.'
                        : "You're signed in as $email. SplitLLM is invite-only — enter the code you were given to finish setting up your account.",
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppTheme.textSecondary),
                  ),
                  const SizedBox(height: 24),
                  TextField(
                    controller: _inviteController,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: 'Invite code',
                      prefixIcon: const Icon(Icons.qr_code),
                      helperText: _accepted ??
                          "A friend's code, or the code from a group link",
                      helperStyle: TextStyle(
                        color: _accepted != null
                            ? AppTheme.successColor
                            : AppTheme.textSecondary,
                      ),
                    ),
                    onChanged: (_) {
                      if (_accepted != null || _error != null) {
                        setState(() {
                          _accepted = null;
                          _error = null;
                        });
                      }
                    },
                    onSubmitted: (_) => _submit(),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    Text(_error!,
                        style: const TextStyle(color: AppTheme.errorColor)),
                  ],
                  const SizedBox(height: 24),
                  SizedBox(
                    height: 50,
                    child: ElevatedButton(
                      onPressed: _isLoading ? null : _submit,
                      child: _isLoading
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Finish signing up'),
                    ),
                  ),
                  TextButton(
                    onPressed: _isLoading ? null : _signOut,
                    child: const Text('Use a different account'),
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
