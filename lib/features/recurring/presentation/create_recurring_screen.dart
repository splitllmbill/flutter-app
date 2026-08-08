import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/currencies.dart';
import '../../../core/providers.dart';
import '../../../core/utils/app_theme.dart';

/// Set up an expense that repeats.
///
/// The schedule is the whole point, so the frequency and the start date are
/// first-class rather than buried behind a toggle. Everything else is the same
/// handful of fields an ordinary expense has.
class CreateRecurringScreen extends ConsumerStatefulWidget {
  /// Pre-selects a group, for when this is reached from inside one.
  final String? eventId;

  const CreateRecurringScreen({super.key, this.eventId});

  @override
  ConsumerState<CreateRecurringScreen> createState() =>
      _CreateRecurringScreenState();
}

class _CreateRecurringScreenState extends ConsumerState<CreateRecurringScreen> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _amountController = TextEditingController();

  String _frequency = 'monthly';
  String _category = 'Entertainment';
  DateTime _startDate = DateTime.now();
  DateTime? _endDate;
  String? _eventId;
  List<Map<String, dynamic>> _events = [];
  bool _isLoadingEvents = true;
  bool _isSaving = false;

  static const _frequencies = {
    'weekly': 'Every week',
    'fortnightly': 'Every two weeks',
    'monthly': 'Every month',
    'quarterly': 'Every three months',
    'yearly': 'Every year',
  };

  static const _categories = [
    'General',
    'Food',
    'Transport',
    'Accommodation',
    'Shopping',
    'Entertainment',
    'Utilities',
    'Other',
  ];

  @override
  void initState() {
    super.initState();
    _eventId = widget.eventId;
    _loadEvents();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _loadEvents() async {
    try {
      final response = await ref.read(apiClientProvider).get('/db/user/events');
      final data = response.data;
      final list = data is List ? data : (data['events'] ?? []);
      if (!mounted) return;
      setState(() {
        _events = list.map<Map<String, dynamic>>(
            (e) => Map<String, dynamic>.from(e)).toList();
        _isLoadingEvents = false;
      });
    } catch (_) {
      // Without the list this stays a personal subscription, which is the
      // common case anyway.
      if (mounted) setState(() => _isLoadingEvents = false);
    }
  }

  Future<void> _pickDate({required bool isStart}) async {
    final initial = isStart ? _startDate : (_endDate ?? _startDate);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(DateTime.now().year - 2),
      lastDate: DateTime(DateTime.now().year + 10),
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate != null && _endDate!.isBefore(picked)) _endDate = null;
      } else {
        _endDate = picked;
      }
    });
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isSaving = true);
    try {
      await ref.read(apiClientProvider).post('/db/recurring', data: {
        'expenseName': _nameController.text.trim(),
        'amount': double.parse(_amountController.text.trim()),
        'category': _category,
        'frequency': _frequency,
        'startDate': _iso(_startDate),
        if (_endDate != null) 'endDate': _iso(_endDate!),
        'type': _eventId == null ? 'normal' : 'group',
        if (_eventId != null) ...{
          'eventId': _eventId,
          'splitMode': 'equal',
        },
      });
      if (!mounted) return;
      context.pop(true);
    } on DioException catch (e) {
      if (!mounted) return;
      final detail = e.response?.data is Map
          ? '${(e.response!.data as Map)['detail'] ?? ''}'
          : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(detail.isEmpty ? 'Could not save it' : detail),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  static String _iso(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('New subscription')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            TextFormField(
              controller: _nameController,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                labelText: 'What is it?',
                hintText: 'Netflix, rent, the gym',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  (v == null || v.trim().isEmpty) ? 'Give it a name' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: InputDecoration(
                labelText: 'Amount',
                prefixText: '${Currencies.symbolFor(null)} ',
                border: const OutlineInputBorder(),
              ),
              validator: (v) {
                final amount = double.tryParse((v ?? '').trim());
                if (amount == null) return 'Enter an amount';
                if (amount <= 0) return 'Must be more than zero';
                return null;
              },
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _frequency,
              decoration: const InputDecoration(
                labelText: 'How often',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final entry in _frequencies.entries)
                  DropdownMenuItem(value: entry.key, child: Text(entry.value)),
              ],
              onChanged: (v) => setState(() => _frequency = v ?? 'monthly'),
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              value: _category,
              decoration: const InputDecoration(
                labelText: 'Category',
                border: OutlineInputBorder(),
              ),
              items: [
                for (final category in _categories)
                  DropdownMenuItem(value: category, child: Text(category)),
              ],
              onChanged: (v) => setState(() => _category = v ?? 'General'),
            ),
            const SizedBox(height: 16),
            _DateField(
              label: 'First charge',
              value: _iso(_startDate),
              onTap: () => _pickDate(isStart: true),
            ),
            const SizedBox(height: 8),
            _DateField(
              label: 'Stop after (optional)',
              value: _endDate == null ? 'Never' : _iso(_endDate!),
              onTap: () => _pickDate(isStart: false),
              onClear: _endDate == null ? null : () => setState(() => _endDate = null),
            ),
            const SizedBox(height: 16),
            if (_isLoadingEvents)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 12),
                child: Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              )
            else if (_events.isNotEmpty)
              DropdownButtonFormField<String?>(
                value: _eventId,
                decoration: const InputDecoration(
                  labelText: 'Charge to',
                  helperText: 'A group subscription splits equally across '
                      'whoever is in the group when it charges.',
                  helperMaxLines: 2,
                  border: OutlineInputBorder(),
                ),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Just me')),
                  for (final event in _events)
                    DropdownMenuItem(
                      value: '${event['id'] ?? event['_id']}',
                      child: Text('${event['eventName'] ?? 'Group'}'),
                    ),
                ],
                onChanged: (v) => setState(() => _eventId = v),
              ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _isSaving ? null : _save,
              child: _isSaving
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Add subscription'),
            ),
            const SizedBox(height: 8),
            const Text(
              'The first expense is added straight away if the first charge is '
              'today or earlier.',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }
}

class _DateField extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  const _DateField({
    required this.label,
    required this.value,
    required this.onTap,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
          suffixIcon: onClear == null
              ? const Icon(Icons.calendar_today, size: 18)
              : IconButton(
                  icon: const Icon(Icons.clear, size: 18),
                  onPressed: onClear,
                ),
        ),
        child: Text(value),
      ),
    );
  }
}
