import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/currencies.dart';
import '../../../core/providers.dart';
import '../../../core/utils/app_theme.dart';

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
  final _memberEmailController = TextEditingController();
  final List<String> _memberEmails = [];
  String _currency = Currencies.defaultCode;
  String _originalCurrency = Currencies.defaultCode;
  int _expenseCount = 0;
  bool _isLoading = false;
  bool _isEditing = false;

  @override
  void initState() {
    super.initState();
    _isEditing = widget.eventId != null;
    if (_isEditing) {
      _loadEvent();
    } else {
      _loadDefaultCurrency();
    }
  }

  Future<void> _loadDefaultCurrency() async {
    try {
      final api = ref.read(apiClientProvider);
      final response = await api.get('/db/user/account');
      if (mounted) {
        setState(() => _currency =
            response.data['defaultCurrency'] ?? Currencies.defaultCode);
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _memberEmailController.dispose();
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
        _originalCurrency = _currency;
        _expenseCount = (data['expenses'] as List?)?.length ?? 0;
        final users = data['users'];
        if (users is List) {
          for (final u in users) {
            final email =
                (u is Map) ? (u['email']?.toString() ?? '') : u.toString();
            if (email.isNotEmpty && !_memberEmails.contains(email)) {
              _memberEmails.add(email);
            }
          }
        }
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  void _addMember() {
    final email = _memberEmailController.text.trim();
    if (email.isNotEmpty && email.contains('@') && !_memberEmails.contains(email)) {
      setState(() {
        _memberEmails.add(email);
        _memberEmailController.clear();
      });
    }
  }

  Future<void> _submit({bool? applyToExpenses}) async {
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    try {
      final api = ref.read(apiClientProvider);
      final data = <String, dynamic>{
        'eventName': _titleController.text.trim(),
        'description': _descriptionController.text.trim(),
        'users': _memberEmails,
        'currency': _currency,
        if (applyToExpenses != null) 'applyToExpenses': applyToExpenses,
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
    } on DioException catch (e) {
      // The backend refuses to guess what a currency switch should do to the
      // expenses already in the group, so it asks — and so do we.
      final detail = e.response?.data is Map ? e.response!.data['detail'] : null;
      if (e.response?.statusCode == 409 &&
          detail is Map &&
          detail['code'] == 'currency_change_requires_choice') {
        if (!mounted) return;
        setState(() => _isLoading = false);
        final choice = await _askAboutExistingExpenses(
          Map<String, dynamic>.from(detail),
        );
        if (choice != null) await _submit(applyToExpenses: choice);
        return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                'Failed to ${_isEditing ? 'update' : 'create'} event'),
          ),
        );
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

  /// Null means "changed my mind"; true converts history, false keeps it.
  Future<bool?> _askAboutExistingExpenses(Map<String, dynamic> detail) {
    final count = detail['expenseCount'] ?? _expenseCount;
    final from = detail['fromCurrency'] ?? _originalCurrency;
    final to = detail['toCurrency'] ?? _currency;

    return showDialog<bool?>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Update existing transactions?'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'This group has $count transaction${count == 1 ? '' : 's'} '
              'recorded against $from.',
            ),
            const SizedBox(height: 12),
            Text(
              'Converting re-states them all in the new currency at the rate '
              'for each expense\'s own date. Keeping them leaves every '
              'transaction exactly as it was recorded — only new expenses use '
              '$to.',
              style: const TextStyle(
                  color: AppTheme.textSecondary, fontSize: 13),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep as recorded'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Convert all to $to'),
          ),
        ],
      ),
    );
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
                            helperText: _isEditing && _expenseCount > 0
                                ? "You'll be asked what to do with the "
                                    '$_expenseCount existing transaction'
                                    '${_expenseCount == 1 ? '' : 's'}'
                                : 'Expenses in other currencies are converted to this',
                          ),
                          items: Currencies.all
                              .map((c) => DropdownMenuItem(
                                    value: c.code,
                                    child: Text(
                                        '${c.symbol}  ${c.code} — ${c.name}'),
                                  ))
                              .toList(),
                          onChanged: (v) => setState(
                              () => _currency = v ?? Currencies.defaultCode),
                        ),
                        const SizedBox(height: 24),
                        const Text(
                          'Members',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: TextFormField(
                                controller: _memberEmailController,
                                decoration: const InputDecoration(
                                  hintText: 'Enter member email',
                                  prefixIcon: Icon(Icons.person_add),
                                ),
                                onFieldSubmitted: (_) => _addMember(),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              onPressed: _addMember,
                              icon: const Icon(Icons.add_circle, color: AppTheme.primaryColor),
                              iconSize: 36,
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: _memberEmails
                              .map((email) => Chip(
                                    label: Text(email, style: const TextStyle(fontSize: 13)),
                                    deleteIcon: const Icon(Icons.close, size: 18),
                                    onDeleted: () => setState(() => _memberEmails.remove(email)),
                                  ))
                              .toList(),
                        ),
                        const SizedBox(height: 32),
                        SizedBox(
                          height: 50,
                          child: ElevatedButton(
                            onPressed: _isLoading ? null : () => _submit(),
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
}
