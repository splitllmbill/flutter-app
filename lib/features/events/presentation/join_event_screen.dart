import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/utils/app_theme.dart';
import '../../../core/utils/helpers.dart';

/// Landing screen for a group's share link — "claim your spot".
///
/// Groups usually exist before everyone in them has an account: members get
/// added by email, or arrive as names in a Splitwise import. The link lets the
/// real person take over that placeholder, so their share of the history
/// follows them instead of being stranded on a name.
class JoinEventScreen extends ConsumerStatefulWidget {
  final String code;

  const JoinEventScreen({super.key, required this.code});

  @override
  ConsumerState<JoinEventScreen> createState() => _JoinEventScreenState();
}

class _JoinEventScreenState extends ConsumerState<JoinEventScreen> {
  Map<String, dynamic>? _preview;
  String? _claimMemberId;
  bool _isLoading = true;
  bool _isJoining = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (ref.read(isAuthenticatedProvider)) {
      _loadPreview();
    } else {
      _isLoading = false;
      // Kept so signing up from here comes straight back to the group — the
      // same code doubles as the signup invite.
      final registration = ref.read(registrationServiceProvider);
      registration.rememberJoinCode(widget.code);
      registration.rememberInviteCode(widget.code);
    }
  }

  Future<void> _loadPreview() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      final response = await api.get('/db/event/join/${widget.code}');
      if (!mounted) return;
      setState(() {
        _preview = Map<String, dynamic>.from(response.data);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'This group link is not valid or has been replaced.';
        _isLoading = false;
      });
    }
  }

  Future<void> _join() async {
    setState(() {
      _isJoining = true;
      _error = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      final response = await api.post(
        '/db/event/join/${widget.code}',
        data: {if (_claimMemberId != null) 'claimMemberId': _claimMemberId},
      );
      final data = Map<String, dynamic>.from(response.data);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(data['claimed'] == true
              ? 'Welcome back — your balances are yours again'
              : 'You joined ${data['eventName'] ?? 'the group'}'),
          backgroundColor: AppTheme.successColor,
        ),
      );
      context.go('/event/${data['eventId']}');
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = 'Could not join this group. Please try again.');
    } finally {
      if (mounted) setState(() => _isJoining = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAuthenticated = ref.watch(isAuthenticatedProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Join group')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: !isAuthenticated
                ? _buildSignInPrompt()
                : _isLoading
                    ? const Padding(
                        padding: EdgeInsets.all(48),
                        child: CircularProgressIndicator(),
                      )
                    : _preview == null
                        ? _buildError()
                        : _buildPreview(),
          ),
        ),
      ),
    );
  }

  Widget _buildSignInPrompt() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        const Icon(Icons.group_add_rounded,
            size: 64, color: AppTheme.primaryColor),
        const SizedBox(height: 20),
        const Text(
          "You've been invited to a group",
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'Sign in — or create an account — to see the group and claim your '
          'spot in it. This link is also your invite code.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 28),
        SizedBox(
          height: 50,
          child: ElevatedButton(
            onPressed: () => context.go('/login'),
            child: const Text('Continue'),
          ),
        ),
      ],
    );
  }

  Widget _buildError() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: 40),
        const Icon(Icons.link_off, size: 56, color: AppTheme.textSecondary),
        const SizedBox(height: 16),
        Text(_error ?? 'This group link is not valid.',
            textAlign: TextAlign.center),
        const SizedBox(height: 24),
        TextButton(
          onPressed: () => context.go('/events'),
          child: const Text('Back to groups'),
        ),
      ],
    );
  }

  Widget _buildChoice({
    required String? id,
    required String title,
    String subtitle = '',
    String? avatar,
  }) {
    final selected = _claimMemberId == id;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: () => setState(() => _claimMemberId = id),
        leading: avatar == null
            ? null
            : CircleAvatar(
                backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.15),
                child: Text(avatar),
              ),
        title: Text(title),
        subtitle: subtitle.isEmpty
            ? null
            : Text(subtitle, style: const TextStyle(fontSize: 12)),
        trailing: Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
          color: selected ? AppTheme.primaryColor : AppTheme.textSecondary,
        ),
      ),
    );
  }

  Widget _buildPreview() {
    final preview = _preview!;
    final claimable = List<Map<String, dynamic>>.from(
      (preview['claimableMembers'] as List? ?? [])
          .map((m) => Map<String, dynamic>.from(m)),
    );
    final alreadyMember = preview['isMember'] == true;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  preview['eventName'] ?? 'Group',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.bold),
                ),
                if ((preview['description'] ?? '').toString().isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(preview['description'],
                      style: const TextStyle(color: AppTheme.textSecondary)),
                ],
                const SizedBox(height: 8),
                Text(
                  '${preview['memberCount'] ?? 0} members • ${preview['currency'] ?? ''}',
                  style: const TextStyle(
                      color: AppTheme.textSecondary, fontSize: 13),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (alreadyMember) ...[
          const Text("You're already in this group."),
          const SizedBox(height: 16),
          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: () => context.go('/event/${preview['eventId']}'),
              child: const Text('Open group'),
            ),
          ),
        ] else ...[
          if (claimable.isNotEmpty) ...[
            const Text(
              'Is one of these you?',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 4),
            const Text(
              'Claiming a spot brings its expenses and balances over to you.',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
            ),
            const SizedBox(height: 8),
            ...claimable.map(
              (member) => _buildChoice(
                id: member['id']?.toString(),
                title: member['name'] ?? 'Unknown',
                subtitle: (member['email'] ?? '').toString(),
                avatar: AppUtils.initial(member['name']),
              ),
            ),
            _buildChoice(
              id: null,
              title: 'None of these — add me as a new member',
            ),
            const SizedBox(height: 16),
          ],
          if (_error != null) ...[
            Text(_error!, style: const TextStyle(color: AppTheme.errorColor)),
            const SizedBox(height: 12),
          ],
          SizedBox(
            height: 50,
            child: ElevatedButton(
              onPressed: _isJoining ? null : _join,
              child: _isJoining
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.white),
                    )
                  : Text(_claimMemberId == null
                      ? 'Join group'
                      : 'This is me — claim spot'),
            ),
          ),
        ],
      ],
    );
  }
}
