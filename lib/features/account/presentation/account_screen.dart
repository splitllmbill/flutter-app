import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/constants/constants.dart';
import '../../../core/constants/currencies.dart';
import '../../../core/providers.dart';
import '../../../core/utils/app_theme.dart';
import '../../../core/utils/helpers.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/widgets/fx_rates_editor.dart';

class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  Map<String, dynamic>? _account;
  bool _isLoading = true;
  bool _isEditing = false;
  final _nameController = TextEditingController();
  final _upiController = TextEditingController();
  String _defaultCurrency = Currencies.defaultCode;
  Map<String, double> _fxRates = {};
  List<dynamic> _invitedUsers = [];

  @override
  void initState() {
    super.initState();
    _loadAccount();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _upiController.dispose();
    super.dispose();
  }

  Future<void> _loadAccount() async {
    setState(() => _isLoading = true);
    try {
      final api = ref.read(apiClientProvider);
      final response = await api.get('/db/user/account');
      final invitesResponse = await api.get('/db/user/invites');
      setState(() {
        _account = response.data;
        _invitedUsers = invitesResponse.data;
        _nameController.text = _account?['name'] ?? '';
        _upiController.text = _account?['upiId'] ?? _account?['upi_id'] ?? '';
        _defaultCurrency =
            _account?['defaultCurrency'] ?? Currencies.defaultCode;
        _fxRates = parseFxRates(_account?['fxRates']);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(e, fallback: 'Failed to load account details.'))),
      );
    }
  }

  Future<void> _updateAccount() async {
    try {
      final newName = _nameController.text.trim();
      final newUpi = _upiController.text.trim();
      
      await ref.read(apiClientProvider).put('/db/user/account', data: {
        'name': newName,
        'upiId': newUpi,
        'defaultCurrency': _defaultCurrency,
        'fxRates': _fxRates,
      });
      
      // Also update Supabase metadata so the auth provider sees the new name
      try {
        await Supabase.instance.client.auth.updateUser(
          UserAttributes(data: {'full_name': newName}),
        );
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _isEditing = false;
        if (_account != null) {
          _account!['name'] = newName;
          _account!['upiId'] = newUpi;
          _account!['defaultCurrency'] = _defaultCurrency;
          _account!['fxRates'] = _fxRates;
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Account updated!'),
            backgroundColor: AppTheme.successColor),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to update')),
      );
    }
  }

  Future<void> _changePassword() async {
    final newPasswordController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Change Password'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: newPasswordController,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'New Password',
                prefixIcon: Icon(Icons.lock),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Change')),
        ],
      ),
    );

    if (confirmed == true && newPasswordController.text.isNotEmpty) {
      try {
        final authService = ref.read(authServiceProvider);
        await authService.updatePassword(newPasswordController.text);
        // Also update backend
        // Supabase holds the credential; this only notifies the backend.
        await ref.read(apiClientProvider).put('/db/changePassword', data: {});
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('Password changed!'),
                backgroundColor: AppTheme.successColor),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text(
                    'Failed to change password. You may need to re-login first.')),
          );
        }
      }
    }
    newPasswordController.dispose();
  }

  void _showQRCode() {
    final friendCode =
        _account?['friendCode'] ?? _account?['friend_code'] ?? '';
    // The QR encodes the invite *link*, not the bare code: scanning it then
    // opens signup with the code already filled in, instead of leaving the
    // scanner holding eight characters and no idea what to do with them.
    final inviteLink = AppConstants.inviteLink(friendCode);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Your Friend Code'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (friendCode.isNotEmpty)
              SizedBox(
                width: 200,
                height: 200,
                child: QrImageView(
                  data: inviteLink,
                  size: 200,
                  backgroundColor: Colors.white,
                ),
              ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.cardColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      friendCode,
                      style: const TextStyle(
                          fontWeight: FontWeight.w600, fontSize: 16),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.copy, size: 20),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: friendCode));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Copied to clipboard!')),
                      );
                    },
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SelectableText(
              inviteLink,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: inviteLink));
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Invite link copied!')),
                );
              },
              icon: const Icon(Icons.link, size: 18),
              label: const Text('Copy invite link'),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
        ],
      ),
    );
  }

  Future<void> _signOut() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign Out'),
        content: const Text('Are you sure you want to sign out?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style:
                ElevatedButton.styleFrom(backgroundColor: AppTheme.errorColor),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        await ref.read(apiClientProvider).post('/db/logout');
      } catch (_) {}
      await ref.read(authServiceProvider).signOut();
    }
  }

  Future<void> _deleteAccount() async {
    final confirmController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Account'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'This permanently erases your profile and personal expenses. '
              'Expenses shared with friends are kept for their balances but '
              'will show "Deleted User" instead of you. This cannot be '
              'undone.\n\nType DELETE to confirm.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: confirmController,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'DELETE'),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () =>
                Navigator.pop(ctx, confirmController.text.trim() == 'DELETE'),
            style:
                ElevatedButton.styleFrom(backgroundColor: AppTheme.errorColor),
            child: const Text('Delete Forever'),
          ),
        ],
      ),
    );
    confirmController.dispose();
    if (confirmed != true) return;

    setState(() => _isLoading = true);
    try {
      await ref.read(apiClientProvider).delete('/db/user/account');
      // Signing out flips the auth state; the router lands on /.
      await ref.read(authServiceProvider).signOut();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(e, fallback: 'Failed to delete account.'))),
      );
    }
  }

  Future<void> _submitIssue() async {
    final titleController = TextEditingController();
    final descriptionController = TextEditingController();
    String issueType = 'feature_request';

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              title: const Text('Submit Feedback'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    DropdownButtonFormField<String>(
                      value: issueType,
                      decoration: const InputDecoration(labelText: 'Type'),
                      items: const [
                        DropdownMenuItem(value: 'feature_request', child: Text('Feature Request')),
                        DropdownMenuItem(value: 'issue', child: Text('Issue / Bug')),
                      ],
                      onChanged: (v) => setState(() => issueType = v!),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: titleController,
                      decoration: const InputDecoration(labelText: 'Title'),
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: descriptionController,
                      decoration: const InputDecoration(labelText: 'Description'),
                      maxLines: 3,
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx, false),
                    child: const Text('Cancel')),
                ElevatedButton(
                    onPressed: () => Navigator.pop(ctx, true),
                    child: const Text('Submit')),
              ],
            );
          }
        );
      },
    );

    if (confirmed == true && titleController.text.isNotEmpty) {
      try {
        await ref.read(apiClientProvider).post('/db/issues/', data: {
          'type': issueType,
          'title': titleController.text,
          'description': descriptionController.text,
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
                content: Text('Feedback submitted successfully!'),
                backgroundColor: AppTheme.successColor),
          );
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to submit feedback')),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateProvider);
    final firebaseUser = authState.whenOrNull(data: (user) => user);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Account'),
        actions: [
          if (!_isEditing)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => setState(() => _isEditing = true),
            ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: Column(
                    children: [
                      // Profile header
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          gradient: AppTheme.cardGradient,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.05)),
                        ),
                        child: Column(
                          children: [
                            CircleAvatar(
                              radius: 40,
                              backgroundColor:
                                  AppTheme.primaryColor.withValues(alpha: 0.2),
                              child: Text(
                                AppUtils.initial(firebaseUser?.displayName ??
                                    _account?['name']),
                                style: const TextStyle(
                                  fontSize: 32,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              firebaseUser?.displayName ??
                                  _account?['name'] ??
                                  'User',
                              style: const TextStyle(
                                  fontSize: 22, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              firebaseUser?.email ?? _account?['email'] ?? '',
                              style: const TextStyle(
                                  color: AppTheme.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Edit fields
                      if (_isEditing) ...[
                        TextFormField(
                          controller: _nameController,
                          decoration: const InputDecoration(
                            labelText: 'Name',
                            prefixIcon: Icon(Icons.person),
                          ),
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _upiController,
                          decoration: const InputDecoration(
                            labelText: 'UPI ID',
                            prefixIcon: Icon(Icons.account_balance),
                          ),
                        ),
                        const SizedBox(height: 16),
                        DropdownButtonFormField<String>(
                          value: _defaultCurrency,
                          decoration: const InputDecoration(
                            labelText: 'Default Currency',
                            prefixIcon: Icon(Icons.currency_exchange),
                          ),
                          items: Currencies.all
                              .map((c) => DropdownMenuItem(
                                    value: c.code,
                                    child: Text(
                                        '${c.symbol}  ${c.code} — ${c.name}'),
                                  ))
                              .toList(),
                          onChanged: (v) => setState(() =>
                              _defaultCurrency = v ?? Currencies.defaultCode),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: () =>
                                    setState(() => _isEditing = false),
                                child: const Text('Cancel'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: ElevatedButton(
                                onPressed: _updateAccount,
                                child: const Text('Save'),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 24),
                      ],

                      // Invited Users
                      if (_invitedUsers.isNotEmpty) ...[
                        Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Invited Users (${_invitedUsers.length})',
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          width: double.infinity,
                          decoration: BoxDecoration(
                            color: AppTheme.cardColor,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: Colors.white.withValues(alpha: 0.05)),
                          ),
                          child: ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: _invitedUsers.length,
                            separatorBuilder: (_, __) => Divider(color: Colors.white.withValues(alpha: 0.1)),
                            itemBuilder: (context, index) {
                              final user = _invitedUsers[index];
                              return ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.2),
                                  child: Text(AppUtils.initial(user['name'])),
                                ),
                                title: Text(user['name'] ?? 'Unknown'),
                                subtitle: Text(user['email'] ?? ''),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 24),
                      ],

                      // Actions
                      _buildActionTile(
                        icon: Icons.qr_code,
                        title: 'Friend Code / QR',
                        subtitle: 'Share your code with friends',
                        onTap: _showQRCode,
                      ),
                      _buildActionTile(
                        icon: Icons.lock_outline,
                        title: 'Change Password',
                        subtitle: 'Update your password',
                        onTap: _changePassword,
                      ),
                      _buildActionTile(
                        icon: Icons.currency_exchange,
                        title: 'Currency',
                        subtitle:
                            '${Currencies.byCode(_defaultCurrency).symbol} ${Currencies.byCode(_defaultCurrency).name} — used for totals across groups',
                        onTap: () => setState(() => _isEditing = true),
                      ),
                      _buildActionTile(
                        icon: Icons.swap_horiz,
                        title: 'Exchange Rates',
                        subtitle: _fxRates.isEmpty
                            ? 'Not set — foreign amounts count as $_defaultCurrency'
                            : '${_fxRates.length} rate${_fxRates.length == 1 ? '' : 's'} into $_defaultCurrency',
                        onTap: _editFxRates,
                      ),
                      _buildActionTile(
                        icon: Icons.credit_card,
                        title: 'Credit Card Bills',
                        subtitle: 'Reminders 10 and 5 days before each due date',
                        onTap: () => context.push('/cards'),
                      ),
                      _buildActionTile(
                        icon: Icons.history,
                        title: 'Activity',
                        subtitle: 'Who changed what — and undo it',
                        onTap: () => context.push('/activity'),
                      ),
                      _buildActionTile(
                        icon: Icons.account_balance,
                        title: 'UPI Settings',
                        subtitle: _upiController.text.isNotEmpty
                            ? _upiController.text
                            : 'Not configured',
                        onTap: () => setState(() => _isEditing = true),
                      ),
                      _buildActionTile(
                        icon: Icons.feedback_outlined,
                        title: 'Submit Feedback',
                        subtitle: 'Feature request or report an issue',
                        onTap: _submitIssue,
                      ),
                      _buildActionTile(
                        icon: Icons.privacy_tip_outlined,
                        title: 'Privacy Policy',
                        subtitle: 'How your data is handled',
                        onTap: () => context.push('/privacy'),
                      ),
                      _buildActionTile(
                        icon: Icons.description_outlined,
                        title: 'Terms of Service',
                        subtitle: 'The rules of using SplitLLM',
                        onTap: () => context.push('/terms'),
                      ),
                      const SizedBox(height: 24),
                      SizedBox(
                        width: double.infinity,
                        height: 50,
                        child: OutlinedButton.icon(
                          onPressed: _signOut,
                          icon: const Icon(Icons.logout,
                              color: AppTheme.errorColor),
                          label: const Text('Sign Out',
                              style: TextStyle(color: AppTheme.errorColor)),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: AppTheme.errorColor),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: TextButton.icon(
                          onPressed: _deleteAccount,
                          icon: const Icon(Icons.delete_forever_outlined,
                              color: AppTheme.errorColor),
                          label: const Text(
                            'Delete Account',
                            style: TextStyle(color: AppTheme.errorColor),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  /// Edit the personal rate table, then persist it on close.
  ///
  /// This table is what converts one-to-one and solo expenses; groups carry
  /// their own. Without it those amounts were silently counted at 1.0.
  Future<void> _editFxRates() async {
    var draft = Map<String, double>.from(_fxRates);
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Your exchange rates'),
          content: SizedBox(
            width: 420,
            child: SingleChildScrollView(
              child: FxRatesEditor(
                baseCurrency: _defaultCurrency,
                rates: draft,
                onChanged: (next) => setDialogState(() => draft = next),
                helperText:
                    'Used for expenses with friends and your own expenses. '
                    'Groups use their own rates instead.',
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved != true) return;
    setState(() => _fxRates = draft);
    await _updateAccount();
  }

  Widget _buildActionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.15),
          child: Icon(icon, color: AppTheme.primaryColor, size: 20),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle,
            style:
                const TextStyle(color: AppTheme.textSecondary, fontSize: 12)),
        trailing:
            const Icon(Icons.chevron_right, color: AppTheme.textSecondary),
      ),
    );
  }
}
