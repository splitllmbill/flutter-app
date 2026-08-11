import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/providers.dart';
import '../../../core/utils/app_theme.dart';
import '../../../core/utils/error_messages.dart';

class AdminDashboardScreen extends ConsumerStatefulWidget {
  const AdminDashboardScreen({super.key});

  @override
  ConsumerState<AdminDashboardScreen> createState() => _AdminDashboardScreenState();
}

class _AdminDashboardScreenState extends ConsumerState<AdminDashboardScreen> with SingleTickerProviderStateMixin {
  late TabController _tabController;
  
  List<dynamic> _users = [];
  List<dynamic> _tree = [];
  List<dynamic> _issues = [];
  Map<String, dynamic> _settings = {};
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _loadData();
  }
  
  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  List<dynamic> _availableModels = [];
  
  // Update state variables parsing from /db/admin/models response
  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final api = ref.read(apiClientProvider);
      final usersRes = await api.get('/db/admin/users');
      final treeRes = await api.get('/db/admin/users/tree');
      final issuesRes = await api.get('/db/admin/issues');
      final modelsRes = await api.get('/db/admin/models');
      final settingsRes = await api.get('/db/admin/settings');

      setState(() {
        _users = usersRes.data;
        _tree = treeRes.data;
        _issues = issuesRes.data;
        _availableModels = modelsRes.data['availableModels'] ?? [];
        _settings = Map<String, dynamic>.from(settingsRes.data);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(friendlyError(e, fallback: 'Failed to load admin data.'))),
      );
    }
  }

  Future<void> _deleteUser(String uid) async {
    try {
      await ref.read(apiClientProvider).delete('/db/admin/users/$uid');
      _loadData();
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to delete user')),
      );
    }
  }

  Future<void> _resetPassword(String uid) async {
    try {
      await ref.read(apiClientProvider).post('/db/admin/users/$uid/reset-password');
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Reset email sent'), backgroundColor: AppTheme.successColor),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to send reset email')),
      );
    }
  }

  Future<void> _setActiveModel(String model) async {
    try {
      await ref.read(apiClientProvider).put('/db/admin/models/active', data: {'activeModel': model});
      // Reload so the ACTIVE badge (driven by model['isActive']) reflects the change.
      _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Active model updated'), backgroundColor: AppTheme.successColor),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to update model')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Dashboard'),
        bottom: TabBar(
          controller: _tabController,
          isScrollable: true,
          tabs: const [
            Tab(icon: Icon(Icons.people), text: 'Users'),
            Tab(icon: Icon(Icons.account_tree), text: 'Invite Tree'),
            Tab(icon: Icon(Icons.model_training), text: 'Models'),
            Tab(icon: Icon(Icons.report_problem), text: 'Issues'),
            Tab(icon: Icon(Icons.settings), text: 'Settings'),
          ],
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildUsersTab(),
                _buildTreeTab(),
                _buildModelsTab(),
                _buildIssuesTab(),
                _buildSettingsTab(),
              ],
            ),
    );
  }

  /// Switch an account on or off. Deactivating closes every data route to
  /// that person until an admin turns them back on.
  Future<void> _setUserStatus(String uid, String status) async {
    try {
      await ref
          .read(apiClientProvider)
          .put('/db/admin/users/$uid/status', data: {'status': status});
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content:
              Text(status == 'active' ? 'User activated' : 'User deactivated'),
          backgroundColor: AppTheme.successColor,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final detail = e is DioException && e.response?.data is Map
          ? '${e.response?.data['detail']}'
          : 'Failed to update status';
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(detail)));
    }
  }

  Widget _buildUsersTab() {
    // Placeholders are counted on their own: they are group bookkeeping, not
    // people who signed up, so folding them into "active" would inflate it.
    final placeholders = _users.where((u) => u['isPhantom'] == true).toList();
    final real = _users.where((u) => u['isPhantom'] != true).toList();
    final active = real.where((u) => _statusOf(u) == 'active').length;
    final pending = real.where((u) => _statusOf(u) == 'pending').length;
    final inactive = real.where((u) => _statusOf(u) == 'inactive').length;

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _users.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _buildStatBadge('Active', '$active'),
                _buildStatBadge('Pending', '$pending'),
                _buildStatBadge('Inactive', '$inactive'),
                if (placeholders.isNotEmpty)
                  _buildStatBadge('Placeholders', '${placeholders.length}'),
              ],
            ),
          );
        }

        final user = _users[index - 1];
        // A placeholder was never a sign-up; active/inactive would be a lie.
        final isPhantom = user['isPhantom'] == true;
        final status = isPhantom ? 'phantom' : _statusOf(user);
        final uid = '${user['firebaseUid']}';

        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: _statusDot(status),
            title: Row(
              children: [
                Flexible(child: Text(user['name'] ?? 'Unknown')),
                const SizedBox(width: 8),
                _statusChip(status),
              ],
            ),
            subtitle: Text('${user['email']} • Role: ${user['role']}'),
            trailing: PopupMenuButton<String>(
              itemBuilder: (context) => [
                if (!isPhantom)
                  status == 'active'
                      ? const PopupMenuItem(
                          value: 'deactivate', child: Text('Deactivate'))
                      : const PopupMenuItem(
                          value: 'activate', child: Text('Activate')),
                const PopupMenuItem(value: 'reset', child: Text('Reset Password')),
                const PopupMenuItem(value: 'delete', child: Text('Delete User')),
              ],
              onSelected: (val) {
                if (val == 'activate') _setUserStatus(uid, 'active');
                if (val == 'deactivate') _setUserStatus(uid, 'inactive');
                if (val == 'reset') _resetPassword(uid);
                if (val == 'delete') _deleteUser(uid);
              },
            ),
          ),
        );
      },
    );
  }

  /// Accounts written before the status field existed have none; they work
  /// normally, so they read as active — the same rule the backend applies.
  String _statusOf(dynamic user) => '${user['status'] ?? 'active'}';

  static const Map<String, ({Color color, String label})> _statusStyles = {
    'active': (color: AppTheme.successColor, label: 'ACTIVE'),
    'inactive': (color: AppTheme.errorColor, label: 'INACTIVE'),
    'pending': (color: Colors.orange, label: 'PENDING INVITE'),
    'phantom': (color: Colors.blueGrey, label: 'PLACEHOLDER'),
  };

  Widget _statusDot(String status) {
    final style = _statusStyles[status] ?? _statusStyles['active']!;
    return Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: style.color, shape: BoxShape.circle),
    );
  }

  Widget _statusChip(String status) {
    final style = _statusStyles[status] ?? _statusStyles['active']!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: style.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: style.color.withValues(alpha: 0.5)),
      ),
      child: Text(
        style.label,
        style: TextStyle(
            color: style.color, fontSize: 9, fontWeight: FontWeight.bold),
      ),
    );
  }

  /// Who invited whom, top to bottom.
  ///
  /// Roots are people nobody here invited: the founding account, and anyone
  /// whose inviter has since deleted their account.
  Widget _buildTreeTab() {
    if (_tree.isEmpty) {
      return const Center(child: Text('No users yet'));
    }
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _tree.length,
      itemBuilder: (context, index) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: _buildTreeNode(_tree[index]),
        ),
      ),
    );
  }

  /// One person and everyone below them. Indentation comes from the nesting
  /// container, so this recurses without tracking a depth.
  Widget _buildTreeNode(dynamic node) {
    final children = (node['children'] as List?) ?? const [];
    final status = node['isPhantom'] == true ? 'phantom' : '${node['status']}';
    final total = node['totalInvited'] ?? 0;

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(12, 6, 8, 6),
      child: Row(
        children: [
          _statusDot(status),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        node['name'] ?? 'Unknown',
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                    const SizedBox(width: 6),
                    if (node['role'] == 'admin')
                      const Padding(
                        padding: EdgeInsets.only(right: 6),
                        child: Icon(Icons.shield,
                            size: 13, color: AppTheme.primaryColor),
                      ),
                    _statusChip(status),
                  ],
                ),
                Text(
                  '${node['email'] ?? ''}'
                  '${total > 0 ? '  •  $total invited' : ''}',
                  style: const TextStyle(
                      fontSize: 12, color: AppTheme.textSecondary),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    if (children.isEmpty) return header;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        // A rail down the left of the subtree: each level of nesting adds one
        // indent and one line, so a deep branch stays readable.
        Container(
          margin: const EdgeInsets.only(left: 18),
          decoration: BoxDecoration(
            border: Border(
              left: BorderSide(color: Colors.white.withValues(alpha: 0.12)),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final child in children) _buildTreeNode(child),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildModelsTab() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _availableModels.length,
      itemBuilder: (context, index) {
        final model = _availableModels[index];
        final isActive = model['isActive'] == true;
        
        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: isActive ? AppTheme.primaryColor : Colors.white.withValues(alpha: 0.05),
              width: isActive ? 2 : 1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(model['name'] ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                          if (isActive) ...[
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppTheme.primaryColor.withValues(alpha: 0.2),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text('ACTIVE', style: TextStyle(color: AppTheme.primaryColor, fontSize: 10, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text('Provider: ${model['provider']}', style: TextStyle(color: Colors.white.withValues(alpha: 0.7))),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          _buildStatBadge('Requests', '${model['totalRequests'] ?? 0}'),
                          const SizedBox(width: 8),
                          _buildStatBadge('Tokens', '${model['totalTokens'] ?? 0}'),
                        ],
                      ),
                    ],
                  ),
                ),
                if (!isActive)
                  ElevatedButton(
                    onPressed: () => _setActiveModel(model['id']),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      side: const BorderSide(color: AppTheme.primaryColor),
                    ),
                    child: const Text('Set Active'),
                  ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildStatBadge(String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('$label: ', style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.5))),
          Text(value, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Future<void> _updateIssueStatus(String issueId, String newStatus) async {
    try {
      await ref.read(apiClientProvider).put('/db/admin/issues/$issueId', data: {'status': newStatus});
      _loadData();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Status updated to $newStatus'), backgroundColor: AppTheme.successColor),
      );
    } catch (e) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Failed to update status')),
      );
    }
  }

  Widget _buildIssuesTab() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _issues.length,
      itemBuilder: (context, index) {
        final issue = _issues[index];
        final type = (issue['type'] ?? 'issue').toString().toLowerCase();
        final status = (issue['status'] ?? 'pending').toString().toLowerCase();
        
        final isFeature = type == 'feature';
        
        Color statusColor = Colors.grey;
        if (status == 'resolved' || status == 'added') statusColor = AppTheme.successColor;
        else if (status == 'cancelled') statusColor = AppTheme.errorColor;
        else if (status == 'future') statusColor = Colors.blue;

        List<PopupMenuEntry<String>> menuItems = [];
        if (isFeature) {
          menuItems = [
            const PopupMenuItem(value: 'pending', child: Text('Mark Pending')),
            const PopupMenuItem(value: 'added', child: Text('Mark Added')),
            const PopupMenuItem(value: 'future', child: Text('Mark Future')),
          ];
        } else {
          menuItems = [
            const PopupMenuItem(value: 'pending', child: Text('Mark Pending')),
            const PopupMenuItem(value: 'resolved', child: Text('Mark Resolved')),
            const PopupMenuItem(value: 'cancelled', child: Text('Mark Cancelled')),
          ];
        }

        return Card(
          margin: const EdgeInsets.only(bottom: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: isFeature ? Colors.purple.withValues(alpha: 0.3) : Colors.orange.withValues(alpha: 0.3)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: (isFeature ? Colors.purple : Colors.orange).withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(isFeature ? Icons.lightbulb_outline : Icons.bug_report, 
                             color: isFeature ? Colors.purple : Colors.orange),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(issue['title'] ?? 'No Title', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: statusColor.withValues(alpha: 0.5)),
                            ),
                            child: Text(
                              status.toUpperCase(),
                              style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(issue['description'] ?? '', style: const TextStyle(color: AppTheme.textSecondary)),
                      const SizedBox(height: 8),
                      Text('By: ${issue['userEmail'] ?? 'Unknown'}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  icon: const Icon(Icons.more_vert),
                  onSelected: (val) => _updateIssueStatus(issue['_id'] ?? issue['id'], val),
                  itemBuilder: (context) => menuItems,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _updateSetting(String key, dynamic value) async {
    try {
      await ref.read(apiClientProvider).put('/db/admin/settings', data: {key: value});
      await _loadData();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Setting updated'), backgroundColor: AppTheme.successColor),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to update setting: ${e.toString().split('Exception:').last.trim()}')),
      );
    }
  }

  Widget _buildSettingsTab() {
    final llmEnabled = _settings['llmEnabled'] == true;
    final emailEnabled = _settings['emailEnabled'] == true;
    final signupsEnabled = _settings['signupsEnabled'] == true;
    final maxSignupLimit = _settings['maxSignupLimit'] ?? 0;
    final defaultCurrency = '${_settings['defaultCurrency'] ?? 'INR'}';
    final emailProvider = '${_settings['emailProvider'] ?? 'zeptomail'}';
    final appBaseUrl = '${_settings['appBaseUrl'] ?? ''}';
    final currentUserCount = _settings['currentUserCount'] ?? 0;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        // ── Feature Toggles ──────────────────────────────────────────
        _settingsSectionHeader('Feature Toggles'),
        const SizedBox(height: 8),
        _buildToggleTile(
          icon: Icons.smart_toy_outlined,
          title: 'AI / LLM Features',
          subtitle: 'Natural language expense parsing and receipt scanning',
          value: llmEnabled,
          onChanged: (v) => _updateSetting('llmEnabled', v),
        ),
        const SizedBox(height: 8),
        _buildToggleTile(
          icon: Icons.email_outlined,
          title: 'Email Notifications',
          subtitle: 'Transactional emails (invites, expense alerts, reminders)',
          value: emailEnabled,
          onChanged: (v) => _updateSetting('emailEnabled', v),
        ),
        const SizedBox(height: 24),

        // ── Signup Control ───────────────────────────────────────────
        _settingsSectionHeader('Signup Control'),
        const SizedBox(height: 8),
        _buildToggleTile(
          icon: Icons.person_add_outlined,
          title: 'Allow New Signups',
          subtitle: signupsEnabled
              ? 'New users can register with an invite code'
              : 'Registration is disabled — no new accounts',
          value: signupsEnabled,
          onChanged: (v) => _updateSetting('signupsEnabled', v),
        ),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.group_outlined, size: 20, color: Colors.white.withValues(alpha: 0.7)),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text('Max Signup Limit', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  maxSignupLimit > 0
                      ? '$currentUserCount / $maxSignupLimit users registered'
                      : '$currentUserCount users registered (no limit)',
                  style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.5)),
                ),
                if (maxSignupLimit > 0 && currentUserCount >= maxSignupLimit)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.errorColor.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppTheme.errorColor.withValues(alpha: 0.4)),
                      ),
                      child: const Text(
                        'LIMIT REACHED — signups auto-disabled',
                        style: TextStyle(color: AppTheme.errorColor, fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    SizedBox(
                      width: 120,
                      child: TextFormField(
                        initialValue: '$maxSignupLimit',
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          isDense: true,
                          hintText: '0 = unlimited',
                          contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        ),
                        onFieldSubmitted: (v) {
                          final n = int.tryParse(v) ?? 0;
                          _updateSetting('maxSignupLimit', n < 0 ? 0 : n);
                        },
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('0 = unlimited', style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.4))),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),

        // ── Defaults ─────────────────────────────────────────────────
        _settingsSectionHeader('Defaults'),
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Icon(Icons.currency_exchange, size: 20, color: Colors.white.withValues(alpha: 0.7)),
                    const SizedBox(width: 12),
                    const Text('Default Currency', style: TextStyle(fontWeight: FontWeight.w600)),
                    const Spacer(),
                    DropdownButton<String>(
                      value: defaultCurrency,
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(value: 'INR', child: Text('INR (₹)')),
                        DropdownMenuItem(value: 'USD', child: Text('USD (\$)')),
                        DropdownMenuItem(value: 'EUR', child: Text('EUR (€)')),
                        DropdownMenuItem(value: 'GBP', child: Text('GBP (£)')),
                        DropdownMenuItem(value: 'JPY', child: Text('JPY (¥)')),
                        DropdownMenuItem(value: 'AUD', child: Text('AUD (A\$)')),
                        DropdownMenuItem(value: 'CAD', child: Text('CAD (C\$)')),
                        DropdownMenuItem(value: 'SGD', child: Text('SGD (S\$)')),
                        DropdownMenuItem(value: 'AED', child: Text('AED (د.إ)')),
                        DropdownMenuItem(value: 'THB', child: Text('THB (฿)')),
                      ],
                      onChanged: (v) {
                        if (v != null) _updateSetting('defaultCurrency', v);
                      },
                    ),
                  ],
                ),
                const Divider(height: 24),
                Row(
                  children: [
                    Icon(Icons.mail_outline, size: 20, color: Colors.white.withValues(alpha: 0.7)),
                    const SizedBox(width: 12),
                    const Text('Email Provider', style: TextStyle(fontWeight: FontWeight.w600)),
                    const Spacer(),
                    DropdownButton<String>(
                      value: emailProvider,
                      underline: const SizedBox.shrink(),
                      items: const [
                        DropdownMenuItem(value: 'zeptomail', child: Text('ZeptoMail')),
                        DropdownMenuItem(value: 'zohomail', child: Text('Zoho Mail (SMTP)')),
                      ],
                      onChanged: (v) {
                        if (v != null) _updateSetting('emailProvider', v);
                      },
                    ),
                  ],
                ),
                const Divider(height: 24),
                Row(
                  children: [
                    Icon(Icons.link, size: 20, color: Colors.white.withValues(alpha: 0.7)),
                    const SizedBox(width: 12),
                    const Text('App Base URL', style: TextStyle(fontWeight: FontWeight.w600)),
                  ],
                ),
                const SizedBox(height: 8),
                TextFormField(
                  initialValue: appBaseUrl,
                  decoration: const InputDecoration(
                    isDense: true,
                    hintText: 'https://splitllm.com',
                    contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                  onFieldSubmitted: (v) {
                    if (v.trim().isNotEmpty) _updateSetting('appBaseUrl', v.trim());
                  },
                ),
                const SizedBox(height: 4),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Used in email links and invite URLs',
                    style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.4)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _settingsSectionHeader(String title) {
    return Text(
      title,
      style: TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.bold,
        color: Colors.white.withValues(alpha: 0.5),
        letterSpacing: 0.8,
      ),
    );
  }

  Widget _buildToggleTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) {
    return Card(
      child: SwitchListTile(
        secondary: Icon(icon, color: value ? AppTheme.primaryColor : Colors.white.withValues(alpha: 0.4)),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        subtitle: Text(subtitle, style: TextStyle(fontSize: 12, color: Colors.white.withValues(alpha: 0.5))),
        value: value,
        activeColor: AppTheme.primaryColor,
        onChanged: onChanged,
      ),
    );
  }
}
