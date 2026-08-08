import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/providers.dart';
import '../../../core/services/account_gate.dart';
import '../../../core/utils/app_theme.dart';

/// The way out of an account that is signed in but cannot do anything.
///
/// Two ways to end up here, and the screen works out which from the account
/// itself rather than from how it was reached:
///
/// * **Pending** — signed up without an invite code. SplitLLM is invite-only,
///   so the account exists but unlocks nothing until a code is redeemed here.
///   Google sign-in can only be checked after the fact — the OAuth redirect
///   leaves no room to ask first — so rather than bouncing anyone back through
///   Google they finish with the session they already have.
/// * **Deactivated** — an admin switched the account off. No code will help,
///   so the form is replaced with an explanation.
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

  /// Which face of the screen to show. Stays false while the server is being
  /// asked; a check that cannot be answered lands on the invite form, which is
  /// the one with something to do about it.
  bool _checked = false;
  bool _isDeactivated = false;

  @override
  void initState() {
    super.initState();
    _loadStatus();
  }

  @override
  void dispose() {
    _inviteController.dispose();
    super.dispose();
  }

  Future<void> _loadStatus() async {
    final status = await ref.read(accountGateProvider).status();
    if (!mounted) return;
    // Already fine — nothing to fix here, so do not strand them on this page.
    if (status == AccountStatus.active) {
      context.go('/home');
      return;
    }
    setState(() {
      _checked = true;
      _isDeactivated = status == AccountStatus.inactive;
    });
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
      final gate = ref.read(accountGateProvider);

      // Check before spending it, so a typo costs nothing.
      final invalid = await gate.validate(code);
      if (invalid != null) {
        setState(() => _error = invalid);
        return;
      }

      // The account already exists (pending) — redeeming the code switches it
      // on rather than creating anything.
      final refused = await gate.activate(code);
      if (!mounted) return;
      if (refused != null) {
        setState(() {
          _error = refused;
          // An admin's decision cannot be undone with a code; say so instead
          // of leaving them retrying a form that will never work.
          if (refused.toLowerCase().contains('deactivated')) {
            _isDeactivated = true;
          }
        });
        return;
      }

      // Resume a group link that was followed before signing in.
      final prefs = await SharedPreferences.getInstance();
      final joinCode = prefs.getString(pendingJoinCodeKey) ?? '';
      await prefs.remove(pendingJoinCodeKey);
      if (!mounted) return;
      context.go(joinCode.isEmpty ? '/home' : '/join/$joinCode');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _signOut() async {
    await ref.read(authServiceProvider).signOut();
    if (mounted) context.go('/');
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
              child: !_checked
                  ? const Center(child: CircularProgressIndicator())
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: _isDeactivated
                          ? _deactivated(email)
                          : _needsInvite(email),
                    ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _deactivated(String email) => [
        const Icon(Icons.lock_outline, size: 56, color: AppTheme.errorColor),
        const SizedBox(height: 20),
        const Text(
          'Account deactivated',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(
          email.isEmpty
              ? 'This account has been switched off by an administrator. '
                  'Get in touch with them to have it restored.'
              : 'The account for $email has been switched off by an '
                  'administrator. Get in touch with them to have it restored.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 24),
        TextButton(onPressed: _signOut, child: const Text('Sign out')),
      ];

  List<Widget> _needsInvite(String email) => [
        const Icon(Icons.key_rounded, size: 56, color: AppTheme.primaryColor),
        const SizedBox(height: 20),
        const Text(
          'One last step',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(
          email.isEmpty
              ? 'SplitLLM is invite-only. Enter the code you were given to '
                  'finish setting up your account.'
              : "You're signed in as $email. SplitLLM is invite-only — enter "
                  'the code you were given to finish setting up your account.',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 24),
        TextField(
          controller: _inviteController,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(
            labelText: 'Invite code',
            prefixIcon: Icon(Icons.qr_code),
            helperText: "A friend's code, or the code from a group link",
          ),
          onChanged: (_) {
            if (_error != null) setState(() => _error = null);
          },
          onSubmitted: (_) => _submit(),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(_error!, style: const TextStyle(color: AppTheme.errorColor)),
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
      ];
}
