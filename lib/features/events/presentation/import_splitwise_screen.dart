import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/currencies.dart';
import '../../../core/providers.dart';
import '../../../core/utils/app_theme.dart';

/// Import a Splitwise group export (CSV) as a new SplitLLM event.
///
/// Flow: pick file -> preview (members/rows parsed by the backend) ->
/// map each CSV member to yourself, a friend, an invite-by-email, or just a
/// name -> import.
///
/// Only *you* have to be identified. Everyone else can stay a name-only
/// placeholder, so an export can be imported without first chasing down four
/// people's email addresses; they claim their own slot later through the
/// group's invite link.
/// With [eventId] set the import tops up a group that already exists, and only
/// the rows that are not in it yet are added — re-exporting after a trip picks
/// up where the last import left off instead of duplicating everything. The
/// backend fingerprints each source row (`importKey`) to decide.
class ImportSplitwiseScreen extends ConsumerStatefulWidget {
  final String? eventId;

  const ImportSplitwiseScreen({super.key, this.eventId});

  @override
  ConsumerState<ImportSplitwiseScreen> createState() =>
      _ImportSplitwiseScreenState();
}

class _MemberMapping {
  // 'me' | 'friend' | 'email' | 'name'. Name-only is the default: it is the
  // one option that needs nothing from the importer.
  String mode = 'name';
  String? friendId;
  final TextEditingController emailController = TextEditingController();

  void dispose() => emailController.dispose();
}

class _ImportSplitwiseScreenState extends ConsumerState<ImportSplitwiseScreen> {
  PlatformFile? _file;
  Map<String, dynamic>? _preview;
  Map<String, dynamic>? _account;
  List<dynamic> _friends = [];
  List<dynamic> _eventMembers = [];
  final Map<String, _MemberMapping> _mappings = {};
  final _eventNameController = TextEditingController();
  String _currency = Currencies.defaultCode;
  bool _isBusy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadContext();
  }

  @override
  void dispose() {
    _eventNameController.dispose();
    for (final m in _mappings.values) {
      m.dispose();
    }
    super.dispose();
  }

  bool get _isTopUp => (widget.eventId ?? '').isNotEmpty;

  Future<void> _loadContext() async {
    try {
      final api = ref.read(apiClientProvider);
      final results = await Future.wait([
        api.get('/db/user/account'),
        api.get('/db/user/friends'),
        if (_isTopUp) api.get('/db/event/${widget.eventId}'),
      ]);
      if (!mounted) return;
      setState(() {
        _account = Map<String, dynamic>.from(results[0].data);
        final friendsData = results[1].data;
        _friends = friendsData is Map
            ? (friendsData['friendsList'] ?? [])
            : (friendsData is List ? friendsData : []);
        if (_isTopUp) {
          final event = Map<String, dynamic>.from(results[2].data);
          _eventNameController.text = event['eventName'] ?? '';
          _currency = event['currency'] ?? _currency;
          _eventMembers = event['users'] as List? ?? [];
        }
      });
    } catch (_) {}
  }

  /// Members already in the group are the best mapping candidates: matching a
  /// CSV name to one of them keeps the top-up on the same people.
  List<dynamic> get _mappingCandidates =>
      _isTopUp && _eventMembers.isNotEmpty ? _eventMembers : _friends;

  Future<void> _pickAndPreview() async {
    final result = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['csv'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    if (file.bytes == null) return;

    setState(() {
      _isBusy = true;
      _error = null;
    });
    try {
      final api = ref.read(apiClientProvider);
      final response = await api.post(
        '/db/import/splitwise/preview',
        jsonBody: false,
        data: FormData.fromMap({
          'file': MultipartFile.fromBytes(file.bytes!, filename: file.name),
          // Lets the preview report how much of this file the group already
          // has, instead of counting every row as new.
          if (_isTopUp) 'eventId': widget.eventId!,
        }),
      );
      final preview = Map<String, dynamic>.from(response.data);
      setState(() {
        _file = file;
        _preview = preview;
        // A top-up keeps the group's own name and currency; only a brand-new
        // import takes its suggestions from the file.
        if (!_isTopUp) {
          _eventNameController.text = preview['suggestedEventName'] ?? '';
          final currencies = List<String>.from(preview['currencies'] ?? []);
          if (currencies.isNotEmpty &&
              Currencies.all.any((c) => c.code == currencies.first)) {
            _currency = currencies.first;
          }
        }
        for (final m in _mappings.values) {
          m.dispose();
        }
        _mappings.clear();
        final myName = (_account?['name'] ?? '').toString().toLowerCase();
        for (final member in List<String>.from(preview['members'] ?? [])) {
          final mapping = _MemberMapping();
          final memberLower = member.toLowerCase();
          // Best-effort auto match: me by name, then friends by name
          if (myName.isNotEmpty &&
              (memberLower.contains(myName) || myName.contains(memberLower))) {
            mapping.mode = 'me';
          } else {
            final friend = _mappingCandidates.cast<Map?>().firstWhere(
                  (f) =>
                      (f?['name'] ?? '').toString().toLowerCase() ==
                      memberLower,
                  orElse: () => null,
                );
            if (friend != null) {
              mapping.mode = 'friend';
              mapping.friendId = friend['id']?.toString();
            }
          }
          _mappings[member] = mapping;
        }
      });
    } catch (e) {
      setState(() => _error = 'Could not read that file: $e');
    } finally {
      setState(() => _isBusy = false);
    }
  }

  String? _validateMappings() {
    if (!_isTopUp && _eventNameController.text.trim().isEmpty) {
      return 'Give the imported group a name';
    }
    var meCount = 0;
    for (final entry in _mappings.entries) {
      final m = entry.value;
      if (m.mode == 'me') meCount++;
      if (m.mode == 'friend' && m.friendId == null) {
        return 'Pick a friend for "${entry.key}"';
      }
      if (m.mode == 'email' &&
          !m.emailController.text.trim().contains('@')) {
        return 'Enter an email for "${entry.key}", or add them by name';
      }
    }
    if (meCount != 1) return 'Map exactly one member to yourself';
    return null;
  }

  Future<void> _import() async {
    final validationError = _validateMappings();
    if (validationError != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(validationError)));
      return;
    }

    setState(() {
      _isBusy = true;
      _error = null;
    });
    try {
      final mapping = <String, Map<String, String>>{};
      _mappings.forEach((member, m) {
        if (m.mode == 'me') {
          mapping[member] = {'userId': _account!['id'].toString()};
        } else if (m.mode == 'friend') {
          mapping[member] = {'userId': m.friendId!};
        } else if (m.mode == 'email') {
          mapping[member] = {
            'email': m.emailController.text.trim(),
            'name': member,
          };
        } else {
          // Name only — nobody is emailed and no account waits for them.
          mapping[member] = {'name': member};
        }
      });

      final api = ref.read(apiClientProvider);
      final response = await api.post(
        '/db/import/splitwise',
        jsonBody: false,
        data: FormData.fromMap({
          'file': MultipartFile.fromBytes(_file!.bytes!,
              filename: _file!.name),
          // eventId tops up an existing group (adding only unseen rows);
          // eventName creates a new one. Never both.
          if (_isTopUp)
            'eventId': widget.eventId!
          else ...{
            'eventName': _eventNameController.text.trim(),
            'currency': _currency,
          },
          'mapping': jsonEncode(mapping),
        }),
      );

      final data = Map<String, dynamic>.from(response.data);
      if (!mounted) return;
      final skipped = (data['skipped'] as List?)?.length ?? 0;
      final duplicates = data['duplicates'] ?? 0;
      final imported = data['imported'] ?? 0;
      final notes = [
        if (duplicates is int && duplicates > 0) '$duplicates already here',
        if (skipped > 0) '$skipped skipped',
      ];
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Imported $imported expense${imported == 1 ? '' : 's'}'
            '${notes.isEmpty ? '' : ' (${notes.join(', ')})'}',
          ),
          backgroundColor: AppTheme.successColor,
        ),
      );
      context.go('/event/${data['eventId']}');
    } catch (e) {
      setState(() => _error = 'Import failed: $e');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Import from Splitwise'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: _preview == null ? _buildPickStep() : _buildMappingStep(),
          ),
        ),
      ),
    );
  }

  Widget _buildPickStep() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 24),
        const Icon(Icons.upload_file_rounded,
            size: 72, color: AppTheme.primaryColor),
        const SizedBox(height: 20),
        const Text(
          'Bring your groups over',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 8),
        const Text(
          'In Splitwise, open a group and choose "Export as spreadsheet". '
          'Upload the CSV here and the whole history — expenses, payments, '
          'currencies and balances — becomes a SplitLLM group.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 28),
        SizedBox(
          height: 52,
          child: ElevatedButton.icon(
            onPressed: _isBusy ? null : _pickAndPreview,
            icon: _isBusy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.folder_open),
            label: Text(_isBusy ? 'Reading…' : 'Choose CSV file'),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 16),
          Text(_error!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.errorColor)),
        ],
      ],
    );
  }

  Widget _buildMappingStep() {
    final preview = _preview!;
    final members = List<String>.from(preview['members'] ?? []);
    final dateRange = preview['dateRange'] ?? {};

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.cardColor,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_file?.name ?? '',
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(
                '${preview['rowCount']} expenses'
                '${(preview['paymentRows'] ?? 0) > 0 ? ' (incl. ${preview['paymentRows']} payments)' : ''}'
                ' • ${dateRange['from'] ?? '?'} → ${dateRange['to'] ?? '?'}'
                ' • ${(preview['currencies'] as List?)?.join(', ') ?? ''}',
                style: const TextStyle(
                    color: AppTheme.textSecondary, fontSize: 13),
              ),
              // On a top-up, how much of this file the group already has is
              // the number that actually matters — it is the difference
              // between "nothing to do" and "four new expenses".
              if (_isTopUp) ...[
                const SizedBox(height: 10),
                Builder(builder: (context) {
                  final isNew = preview['newRowCount'] ?? 0;
                  final dupes = preview['duplicateRowCount'] ?? 0;
                  final nothingNew = isNew is int && isNew == 0;
                  return Row(
                    children: [
                      Icon(
                        nothingNew
                            ? Icons.check_circle_outline
                            : Icons.playlist_add,
                        size: 16,
                        color: nothingNew
                            ? AppTheme.textSecondary
                            : AppTheme.successColor,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          nothingNew
                              ? 'Already up to date — nothing new in this file'
                              : '$isNew new, $dupes already in this group',
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: nothingNew
                                ? AppTheme.textSecondary
                                : AppTheme.successColor,
                          ),
                        ),
                      ),
                    ],
                  );
                }),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        TextFormField(
          controller: _eventNameController,
          readOnly: _isTopUp,
          decoration: const InputDecoration(
            labelText: 'Group name',
            prefixIcon: Icon(Icons.event),
          ),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          value: _currency,
          decoration: const InputDecoration(
            labelText: 'Group currency',
            prefixIcon: Icon(Icons.currency_exchange),
          ),
          dropdownColor: AppTheme.cardColor,
          items: Currencies.all
              .map((c) => DropdownMenuItem(
                    value: c.code,
                    child: Text('${c.symbol}  ${c.code} — ${c.name}'),
                  ))
              .toList(),
          onChanged: (v) =>
              setState(() => _currency = v ?? Currencies.defaultCode),
        ),
        const SizedBox(height: 24),
        const Text('Who is who?',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        const Text(
          'Only you have to be matched. Leave the rest as names — their '
          'balances import either way, and they can claim their own name '
          'later from the group invite link.',
          style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
        ),
        const SizedBox(height: 12),
        ...members.map(_buildMemberCard),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Text(_error!, style: const TextStyle(color: AppTheme.errorColor)),
        ],
        const SizedBox(height: 24),
        SizedBox(
          height: 52,
          child: ElevatedButton.icon(
            onPressed: _isBusy ? null : _import,
            icon: _isBusy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.download_done),
            label: Text(_isBusy ? 'Importing…' : 'Import group'),
          ),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _isBusy
              ? null
              : () => setState(() {
                    _preview = null;
                    _file = null;
                    _error = null;
                  }),
          child: const Text('Choose a different file'),
        ),
      ],
    );
  }

  Widget _buildMemberCard(String member) {
    final mapping = _mappings[member]!;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(member, style: const TextStyle(fontWeight: FontWeight.w600)),
            const SizedBox(height: 10),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'name', label: Text('Name')),
                ButtonSegment(value: 'me', label: Text('Me')),
                ButtonSegment(value: 'friend', label: Text('Friend')),
                ButtonSegment(value: 'email', label: Text('Invite')),
              ],
              showSelectedIcon: false,
              selected: {mapping.mode},
              onSelectionChanged: (val) =>
                  setState(() => mapping.mode = val.first),
            ),
            const SizedBox(height: 10),
            if (mapping.mode == 'friend')
              DropdownButtonFormField<String>(
                value: mapping.friendId,
                decoration: const InputDecoration(
                  labelText: 'Select friend',
                  isDense: true,
                ),
                dropdownColor: AppTheme.cardColor,
                items: _mappingCandidates
                    .map<DropdownMenuItem<String>>(
                        (f) => DropdownMenuItem(
                              value: f['id']?.toString(),
                              // Email included: friends can share a first name,
                              // and the wrong pick silently imports someone
                              // else's balances.
                              child: Text(
                                [f['name'], f['email']]
                                    .where((v) =>
                                        v != null && v.toString().isNotEmpty)
                                    .join(' · '),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ))
                    .toList(),
                onChanged: (v) => setState(() => mapping.friendId = v),
              ),
            if (mapping.mode == 'name')
              const Text(
                'Added as a name only — no email, no invite.',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
              ),
            if (mapping.mode == 'email')
              TextFormField(
                controller: mapping.emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'Email address',
                  hintText: 'They get an invite; balances link on signup',
                  isDense: true,
                ),
              ),
          ],
        ),
      ),
    );
  }
}
