import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/constants.dart';
import '../../../core/constants/currencies.dart';
import '../../../core/providers.dart';
import '../../../core/utils/app_theme.dart';
import '../../../core/widgets/fx_rates_editor.dart';

/// One row in the group's member list.
///
/// A member is either an account that already exists ([id] set — the current
/// user, a friend, or someone added earlier) or a person being added now, by
/// name and optionally by email. Only the latter has no id yet: the backend
/// creates the account when the group is saved.
class _Member {
  final String? id;
  final String name;
  final String email;

  /// Placeholder members are in the group but have not been invited: nobody
  /// emailed them and no account is waiting for them to sign up. They claim
  /// their own slot later, through the group's invite link.
  bool get isPlaceholder => email.isEmpty;

  const _Member({this.id, required this.name, this.email = ''});

  /// What the API takes: an id for existing accounts, otherwise the details
  /// needed to create the member. See event_service._resolve_users.
  Object toPayload() =>
      id ?? {'name': name, if (email.isNotEmpty) 'email': email};

  /// Two members are the same person if they are the same account, or — for
  /// ones not created yet — the same email or the same name.
  bool matches(_Member other) {
    if (id != null && other.id != null) return id == other.id;
    if (email.isNotEmpty && other.email.isNotEmpty) {
      return email.toLowerCase() == other.email.toLowerCase();
    }
    return id == null &&
        other.id == null &&
        name.toLowerCase() == other.name.toLowerCase();
  }
}

class CreateEventScreen extends ConsumerStatefulWidget {
  final String? eventId;
  const CreateEventScreen({super.key, this.eventId});

  @override
  ConsumerState<CreateEventScreen> createState() => _CreateEventScreenState();
}

class _CreateEventScreenState extends ConsumerState<CreateEventScreen> {
  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _descriptionController = TextEditingController();
  final List<_Member> _members = [];
  String? _selfId;
  String _selfInviteCode = '';
  String _currency = Currencies.defaultCode;
  Map<String, double> _fxRates = {};
  bool _simplifyDebts = false;
  bool _hasExpenses = false;
  bool _isLoading = false;

  /// True while the friends list is being fetched for the picker. Without it
  /// the button just sits there, and the second tap fetches it all over again.
  bool _isLoadingFriends = false;
  bool _isEditing = false;

  @override
  void initState() {
    super.initState();
    _isEditing = widget.eventId != null;
    _loadAccount();
    if (_isEditing) {
      _loadEvent();
    }
  }

  Future<void> _loadAccount() async {
    try {
      final api = ref.read(apiClientProvider);
      final response = await api.get('/db/user/account');
      if (!mounted) return;
      setState(() {
        _selfId = response.data['id']?.toString();
        _selfInviteCode = response.data['friendCode']?.toString() ?? '';
        if (!_isEditing) {
          _currency = response.data['defaultCurrency'] ?? Currencies.defaultCode;
        }
      });
    } catch (_) {}
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  Future<void> _loadEvent() async {
    setState(() => _isLoading = true);
    try {
      final api = ref.read(apiClientProvider);
      final response = await api.get('/db/event/${widget.eventId}');
      final data = response.data;
      setState(() {
        // Backend returns eventName + users (list of {id,name,email} objects).
        _titleController.text =
            data['eventName'] ?? data['title'] ?? data['name'] ?? '';
        _descriptionController.text = data['description'] ?? '';
        _currency = data['currency'] ?? Currencies.defaultCode;
        _fxRates = parseFxRates(data['fxRates']);
        _simplifyDebts = data['simplifyDebts'] == true;
        _hasExpenses = (data['expenses'] as List?)?.isNotEmpty ?? false;
        _members
          ..clear()
          ..addAll(_parseMembers(data['users']));
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  List<_Member> _parseMembers(dynamic users) {
    if (users is! List) return const [];
    return users.whereType<Map>().map((u) {
      final email = u['email']?.toString() ?? '';
      return _Member(
        id: u['id']?.toString(),
        name: u['name']?.toString().isNotEmpty == true
            ? u['name'].toString()
            : (email.isNotEmpty ? email.split('@').first : 'Member'),
        email: email,
      );
    }).toList();
  }

  void _addMember(_Member member) {
    if (_members.any((m) => m.matches(member))) return;
    setState(() => _members.add(member));
  }

  Future<void> _pickFriends() async {
    if (_isLoadingFriends) return;
    setState(() => _isLoadingFriends = true);
    List<Map<String, dynamic>> friends;
    try {
      final response = await ref.read(apiClientProvider).get('/db/user/friends');
      friends = ((response.data['friendsList'] as List?) ?? const [])
          .whereType<Map>()
          .map((f) => f.cast<String, dynamic>())
          .toList();
    } catch (_) {
      if (!mounted) return;
      setState(() => _isLoadingFriends = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not load your friends')),
      );
      return;
    }
    if (!mounted) return;
    setState(() => _isLoadingFriends = false);

    final selected = await showModalBottomSheet<List<_Member>>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => _FriendPickerSheet(
        friends: friends,
        alreadyAdded: _members
            .map((m) => m.id)
            .whereType<String>()
            .toSet(),
      ),
    );
    for (final member in selected ?? const <_Member>[]) {
      _addMember(member);
    }
  }

  Future<void> _addByName() async {
    final nameController = TextEditingController();
    final emailController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final member = await showDialog<_Member>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add member'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                controller: nameController,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  prefixIcon: Icon(Icons.person_outline),
                ),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Name is required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email (optional)',
                  prefixIcon: Icon(Icons.mail_outline),
                  helperText: 'Leave blank to add them without inviting.\n'
                      'They can claim their spot later with the group link.',
                  helperMaxLines: 3,
                ),
                validator: (v) {
                  final email = v?.trim() ?? '';
                  if (email.isNotEmpty && !email.contains('@')) {
                    return 'Enter a valid email';
                  }
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              Navigator.pop(
                ctx,
                _Member(
                  name: nameController.text.trim(),
                  email: emailController.text.trim(),
                ),
              );
            },
            child: const Text('Add'),
          ),
        ],
      ),
    );

    nameController.dispose();
    emailController.dispose();
    if (member != null) _addMember(member);
  }

  Future<void> _showInviteLink() async {
    final api = ref.read(apiClientProvider);
    String? code;
    try {
      final response = await api.get('/db/event/${widget.eventId}/invite');
      code = response.data['joinCode']?.toString();
    } catch (_) {}
    if (!mounted) return;
    if (code == null || code.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not create an invite link')),
      );
      return;
    }

    await showDialog<void>(
      context: context,
      builder: (ctx) => _InviteLinkDialog(
        joinCode: code!,
        inviteCode: _selfInviteCode,
        onRotate: () async {
          final response =
              await api.post('/db/event/${widget.eventId}/invite');
          return response.data['joinCode']?.toString() ?? code!;
        },
        onDisable: () => api.delete('/db/event/${widget.eventId}/invite'),
      ),
    );
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    try {
      final api = ref.read(apiClientProvider);
      final data = {
        'eventName': _titleController.text.trim(),
        'description': _descriptionController.text.trim(),
        'users': _members.map((m) => m.toPayload()).toList(),
        'currency': _currency,
        'fxRates': _fxRates,
        'simplifyDebts': _simplifyDebts,
      };

      if (_isEditing) {
        data['id'] = widget.eventId!;
        await api.put('/db/event', data: data);
      } else {
        await api.post('/db/event', data: data);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isEditing ? 'Event updated!' : 'Event created!'),
            backgroundColor: AppTheme.successColor,
          ),
        );
        context.pop(true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to ${_isEditing ? 'update' : 'create'} event')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Event' : 'Create Event'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
      ),
      body: _isLoading && _isEditing
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 600),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: _titleController,
                          decoration: const InputDecoration(
                            labelText: 'Event Name',
                            prefixIcon: Icon(Icons.event),
                          ),
                          validator: (v) =>
                              v == null || v.isEmpty ? 'Event name is required' : null,
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _descriptionController,
                          decoration: const InputDecoration(
                            labelText: 'Description (optional)',
                            prefixIcon: Icon(Icons.description),
                          ),
                          maxLines: 3,
                        ),
                        const SizedBox(height: 16),
                        DropdownButtonFormField<String>(
                          value: _currency,
                          decoration: InputDecoration(
                            labelText: 'Group Currency',
                            prefixIcon: const Icon(Icons.currency_exchange),
                            helperText: _isEditing && _hasExpenses
                                ? 'Locked: the group already has expenses'
                                : 'Expenses in other currencies are converted to this',
                          ),
                          items: Currencies.all
                              .map((c) => DropdownMenuItem(
                                    value: c.code,
                                    child: Text(
                                        '${c.symbol}  ${c.code} — ${c.name}'),
                                  ))
                              .toList(),
                          onChanged: _isEditing && _hasExpenses
                              ? null
                              : (v) => setState(() =>
                                  _currency = v ?? Currencies.defaultCode),
                        ),
                        const SizedBox(height: 24),
                        FxRatesEditor(
                          baseCurrency: _currency,
                          rates: _fxRates,
                          onChanged: (next) =>
                              setState(() => _fxRates = next),
                          helperText:
                              'Set what a foreign currency cost this group. '
                              'Expenses entered in that currency convert at '
                              'this rate; each expense can still override it.',
                        ),
                        const SizedBox(height: 16),
                        Card(
                          child: SwitchListTile(
                            value: _simplifyDebts,
                            onChanged: (v) =>
                                setState(() => _simplifyDebts = v),
                            title: const Text('Simplify debts'),
                            subtitle: const Text(
                              'Settle the whole group in the fewest transfers. '
                              'Everyone still pays or receives the same total, '
                              'but you may pay someone you never shared a bill '
                              'with.',
                              style: TextStyle(fontSize: 12),
                            ),
                            secondary: const Icon(Icons.call_merge),
                          ),
                        ),
                        const SizedBox(height: 24),
                        _buildMembersSection(),
                        const SizedBox(height: 32),
                        SizedBox(
                          height: 50,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : _submit,
                            child: _isLoading
                                ? const SizedBox(
                                    width: 24,
                                    height: 24,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2, color: Colors.white),
                                  )
                                : Text(_isEditing ? 'Update Event' : 'Create Event'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
    );
  }

  Widget _buildMembersSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Members',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _isLoadingFriends ? null : _pickFriends,
                icon: _isLoadingFriends
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.group_add_outlined),
                label: const Text('From friends'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _addByName,
                icon: const Icon(Icons.person_add_alt),
                label: const Text('By name'),
              ),
            ),
          ],
        ),
        if (_isEditing) ...[
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _showInviteLink,
            icon: const Icon(Icons.link),
            label: const Text('Invite with a link'),
          ),
        ],
        const SizedBox(height: 12),
        if (_members.isEmpty)
          Text(
            'No members yet — add your friends, or add people by name and '
            'invite them later.',
            style: TextStyle(
              fontSize: 12,
              color: Theme.of(context).hintColor,
            ),
          ),
        ..._members.map(_buildMemberTile),
      ],
    );
  }

  Widget _buildMemberTile(_Member member) {
    final isSelf = member.id != null && member.id == _selfId;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      dense: true,
      leading: CircleAvatar(
        radius: 18,
        backgroundColor: member.isPlaceholder
            ? AppTheme.cardColor
            : AppTheme.primaryColor.withValues(alpha: 0.15),
        child: Text(
          member.name.isNotEmpty ? member.name[0].toUpperCase() : '?',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
      title: Text(isSelf ? '${member.name} (you)' : member.name),
      subtitle: Text(
        member.email.isNotEmpty ? member.email : 'Not invited yet',
        style: TextStyle(
          fontSize: 12,
          fontStyle: member.isPlaceholder ? FontStyle.italic : null,
        ),
      ),
      trailing: isSelf
          ? null
          : IconButton(
              icon: const Icon(Icons.close, size: 20),
              tooltip: 'Remove',
              onPressed: () => setState(() => _members.remove(member)),
            ),
    );
  }
}

/// Multi-select list of the user's friends. Emails are always shown: two
/// friends can share a first name, and picking the wrong one silently splits
/// the bill with a stranger.
class _FriendPickerSheet extends StatefulWidget {
  final List<Map<String, dynamic>> friends;
  final Set<String> alreadyAdded;

  const _FriendPickerSheet({required this.friends, required this.alreadyAdded});

  @override
  State<_FriendPickerSheet> createState() => _FriendPickerSheetState();
}

class _FriendPickerSheetState extends State<_FriendPickerSheet> {
  final Set<String> _selected = {};
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final visible = widget.friends.where((f) {
      if (query.isEmpty) return true;
      final name = (f['name'] ?? '').toString().toLowerCase();
      final email = (f['email'] ?? '').toString().toLowerCase();
      return name.contains(query) || email.contains(query);
    }).toList();

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 16,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text('Add friends',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(
                hintText: 'Search by name or email',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 8),
            if (widget.friends.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'You have no friends yet. Add people by name instead, or '
                  'share your invite code from Account.',
                  textAlign: TextAlign.center,
                ),
              )
            else
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.45,
                ),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: visible.length,
                  itemBuilder: (ctx, i) {
                    final friend = visible[i];
                    final id = friend['id']?.toString() ?? '';
                    final already = widget.alreadyAdded.contains(id);
                    return CheckboxListTile(
                      value: already || _selected.contains(id),
                      onChanged: already
                          ? null
                          : (checked) => setState(() {
                                if (checked == true) {
                                  _selected.add(id);
                                } else {
                                  _selected.remove(id);
                                }
                              }),
                      title: Text(friend['name']?.toString() ?? ''),
                      subtitle: Text(
                        already
                            ? '${friend['email'] ?? ''} · already in this group'
                            : (friend['email']?.toString() ?? ''),
                        style: const TextStyle(fontSize: 12),
                      ),
                    );
                  },
                ),
              ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: () => Navigator.pop(
                context,
                widget.friends
                    .where((f) => _selected.contains(f['id']?.toString()))
                    .map((f) => _Member(
                          id: f['id']?.toString(),
                          name: f['name']?.toString() ?? '',
                          email: f['email']?.toString() ?? '',
                        ))
                    .toList(),
              ),
              child: Text(_selected.isEmpty
                  ? 'Done'
                  : 'Add ${_selected.length} ${_selected.length == 1 ? 'friend' : 'friends'}'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Shows the group's join link, and the two ways to take it back: issue a new
/// one (old links die) or turn link joining off entirely.
class _InviteLinkDialog extends StatefulWidget {
  final String joinCode;

  /// The sharer's own invite code, so a visitor who signs up is credited to
  /// them rather than to the group.
  final String inviteCode;
  final Future<String> Function() onRotate;
  final Future<void> Function() onDisable;

  const _InviteLinkDialog({
    required this.joinCode,
    required this.inviteCode,
    required this.onRotate,
    required this.onDisable,
  });

  @override
  State<_InviteLinkDialog> createState() => _InviteLinkDialogState();
}

class _InviteLinkDialogState extends State<_InviteLinkDialog> {
  late String _code = widget.joinCode;
  bool _busy = false;

  String get _link =>
      AppConstants.groupJoinLink(_code, inviteCode: widget.inviteCode);

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Group invite link'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Anyone with this link can join the group. They sign in (or sign '
            'up) first, then pick which member they are.',
            style: TextStyle(fontSize: 13),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppTheme.cardColor,
              borderRadius: BorderRadius.circular(8),
            ),
            child: SelectableText(_link, style: const TextStyle(fontSize: 13)),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  try {
                    await widget.onDisable();
                    if (context.mounted) Navigator.pop(context);
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
          child: const Text('Turn off'),
        ),
        TextButton(
          onPressed: _busy
              ? null
              : () async {
                  setState(() => _busy = true);
                  try {
                    final next = await widget.onRotate();
                    if (mounted) setState(() => _code = next);
                  } finally {
                    if (mounted) setState(() => _busy = false);
                  }
                },
          child: const Text('New link'),
        ),
        ElevatedButton.icon(
          onPressed: () {
            Clipboard.setData(ClipboardData(text: _link));
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Invite link copied!')),
            );
          },
          icon: const Icon(Icons.copy, size: 18),
          label: const Text('Copy'),
        ),
      ],
    );
  }
}
