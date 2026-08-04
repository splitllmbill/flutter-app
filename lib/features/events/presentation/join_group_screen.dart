import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/providers.dart';
import '../../../core/utils/app_theme.dart';

/// Landing screen for a group invite link (`/join/<code>`).
///
/// Reachable signed out on purpose — the whole point of the link is to be
/// followed by someone who may not have an account. The preview it shows then
/// is deliberately thin (name and size only); everything else waits until the
/// visitor has signed in.
class JoinGroupScreen extends ConsumerStatefulWidget {
  final String joinCode;

  /// The sharer's personal invite code, carried in the link's query string.
  /// Registration needs one, and using theirs (rather than the group's own
  /// code) is what keeps "who invited whom" intact. Ignored for visitors who
  /// already have an account.
  final String inviteCode;

  const JoinGroupScreen({
    super.key,
    required this.joinCode,
    this.inviteCode = '',
  });

  @override
  ConsumerState<JoinGroupScreen> createState() => _JoinGroupScreenState();
}

class _JoinGroupScreenState extends ConsumerState<JoinGroupScreen> {
  Map<String, dynamic>? _preview;
  List<Map<String, dynamic>> _claimable = const [];
  String? _claimId;
  bool _loading = true;
  bool _joining = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = ref.read(apiClientProvider);
    try {
      final preview = await api.get('/db/join/${widget.joinCode}');
      _preview = (preview.data as Map).cast<String, dynamic>();
    } catch (_) {
      if (mounted) {
        setState(() {
          _loading = false;
          _error = 'This invite link is not valid or has been turned off.';
        });
      }
      return;
    }

    if (ref.read(isAuthenticatedProvider)) {
      try {
        final res = await api.get('/db/join/${widget.joinCode}/claimable');
        _claimable = ((res.data['members'] as List?) ?? const [])
            .whereType<Map>()
            .map((m) => m.cast<String, dynamic>())
            .toList();
      } catch (_) {
        _claimable = const [];
      }
    }
    if (mounted) setState(() => _loading = false);
  }

  /// Park the join code so the login screen brings the visitor back here once
  /// they have an account, and hand it the invite code to pre-fill.
  ///
  /// Falls back to the group's own join code when the link carried no personal
  /// one (someone trimmed the query string): the backend accepts either, and
  /// credits the group's creator in that case.
  Future<void> _signInFirst({required bool signUp}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(pendingJoinCodeKey, widget.joinCode);
    final invite =
        widget.inviteCode.isNotEmpty ? widget.inviteCode : widget.joinCode;
    if (mounted) {
      context.go('/login?invite=$invite${signUp ? '&mode=signup' : ''}');
    }
  }

  Future<void> _join() async {
    setState(() {
      _joining = true;
      _error = null;
    });
    try {
      final res = await ref.read(apiClientProvider).post(
            '/db/join/${widget.joinCode}',
            data: {if (_claimId != null) 'claimMemberId': _claimId},
          );
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(pendingJoinCodeKey);
      if (!mounted) return;
      final eventId = res.data['eventId']?.toString() ?? '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.data['alreadyMember'] == true
              ? "You're already in this group"
              : 'Joined ${res.data['eventName'] ?? 'the group'}!'),
          backgroundColor: AppTheme.successColor,
        ),
      );
      context.go(eventId.isEmpty ? '/events' : '/event/$eventId');
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not join this group. Try again.');
      }
    } finally {
      if (mounted) setState(() => _joining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAuthenticated = ref.watch(isAuthenticatedProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Join group')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _preview == null
                    ? _buildError()
                    : _buildInvite(isAuthenticated),
          ),
        ),
      ),
    );
  }

  Widget _buildError() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.link_off, size: 56, color: AppTheme.errorColor),
        const SizedBox(height: 16),
        Text(_error ?? 'This invite link is not valid.',
            textAlign: TextAlign.center),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: () => context.go('/'),
          child: const Text('Go home'),
        ),
      ],
    );
  }

  Widget _buildInvite(bool isAuthenticated) {
    final memberCount = _preview!['memberCount'] ?? 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.groups_rounded, size: 56, color: AppTheme.primaryColor),
        const SizedBox(height: 16),
        Text(
          _preview!['eventName']?.toString() ?? 'A group',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        Text(
          "You've been invited to join · $memberCount "
          "${memberCount == 1 ? 'member' : 'members'}",
          textAlign: TextAlign.center,
          style: TextStyle(color: Theme.of(context).hintColor),
        ),
        const SizedBox(height: 24),
        if (!isAuthenticated) ...[
          ElevatedButton(
            onPressed: () => _signInFirst(signUp: true),
            child: const Text('Sign up to join'),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            onPressed: () => _signInFirst(signUp: false),
            child: const Text('I already have an account'),
          ),
          const SizedBox(height: 8),
          Text(
            "You'll come straight back here afterwards.",
            textAlign: TextAlign.center,
            style: TextStyle(
                fontSize: 12, color: Theme.of(context).hintColor),
          ),
        ] else ...[
          if (_claimable.isNotEmpty) ...[
            const Text('Which member are you?',
                style: TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            Text(
              'Pick the name someone added for you and their share of past '
              'expenses becomes yours.',
              style:
                  TextStyle(fontSize: 12, color: Theme.of(context).hintColor),
            ),
            const SizedBox(height: 8),
            RadioGroup<String?>(
              groupValue: _claimId,
              onChanged: (v) => setState(() => _claimId = v),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ..._claimable.map(
                    (m) => RadioListTile<String?>(
                      value: m['id']?.toString(),
                      title: Text(m['name']?.toString() ?? ''),
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                  const RadioListTile<String?>(
                    value: null,
                    title: Text("I'm none of these — add me as new"),
                    contentPadding: EdgeInsets.zero,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
          ],
          if (_error != null) ...[
            Text(_error!,
                style: const TextStyle(color: AppTheme.errorColor),
                textAlign: TextAlign.center),
            const SizedBox(height: 12),
          ],
          ElevatedButton(
            onPressed: _joining ? null : _join,
            child: _joining
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Join group'),
          ),
        ],
      ],
    );
  }
}
