import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/constants/currencies.dart';
import '../../../core/providers.dart';
import '../../../core/utils/app_theme.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/helpers.dart';

/// Credit-card bill dates, and the reminders they drive.
///
/// This tracks *when* a bill is due, nothing more — no card number beyond the
/// last four the user types to tell their own cards apart, no issuer link, no
/// balance. It is a calendar, and the empty state says so.
class CardsScreen extends ConsumerStatefulWidget {
  const CardsScreen({super.key});

  @override
  ConsumerState<CardsScreen> createState() => _CardsScreenState();
}

class _CardsScreenState extends ConsumerState<CardsScreen> {
  List<Map<String, dynamic>> _cards = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final res = await ref.read(apiClientProvider).get('/db/cards');
      if (!mounted) return;
      setState(() {
        _cards = asMapList(res.data);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(friendlyError(e, fallback: 'Could not load cards.'))),
      );
    }
  }

  Future<void> _edit({Map<String, dynamic>? card}) async {
    final nameController =
        TextEditingController(text: card?['name']?.toString() ?? '');
    final last4Controller =
        TextEditingController(text: card?['last4']?.toString() ?? '');
    final amountController = TextEditingController(
        text: card?['amount'] != null ? '${card!['amount']}' : '');
    var dueDay = (card?['dueDay'] as num?)?.toInt() ?? 1;
    var currency = card?['currency']?.toString() ?? Currencies.defaultCode;
    var remindersEnabled = card?['remindersEnabled'] != false;
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(card == null ? 'Add a card' : 'Edit card'),
          content: SizedBox(
            width: 400,
            child: Form(
              key: formKey,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: nameController,
                      decoration: const InputDecoration(
                        labelText: 'Card name',
                        hintText: 'e.g. HDFC Regalia',
                        prefixIcon: Icon(Icons.credit_card),
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? 'Give the card a name'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: last4Controller,
                      keyboardType: TextInputType.number,
                      maxLength: 4,
                      decoration: const InputDecoration(
                        labelText: 'Last 4 digits (optional)',
                        counterText: '',
                        helperText:
                            'Only to tell your cards apart. Never enter the '
                            'full number.',
                        helperMaxLines: 2,
                      ),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      value: dueDay,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Bill due day',
                        helperText:
                            'The bill repeats monthly. Months that end sooner '
                            'use their last day.',
                        helperMaxLines: 2,
                        prefixIcon: Icon(Icons.event),
                      ),
                      dropdownColor: AppTheme.cardColor,
                      items: [
                        for (var d = 1; d <= 31; d++)
                          DropdownMenuItem(value: d, child: Text('Day $d')),
                      ],
                      onChanged: (v) =>
                          setDialogState(() => dueDay = v ?? dueDay),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextFormField(
                            controller: amountController,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                                    decimal: true),
                            decoration: const InputDecoration(
                              labelText: 'Typical amount (optional)',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: DropdownButtonFormField<String>(
                            value: currency,
                            decoration:
                                const InputDecoration(labelText: 'Currency'),
                            dropdownColor: AppTheme.cardColor,
                            items: Currencies.all
                                .map((c) => DropdownMenuItem(
                                      value: c.code,
                                      child: Text('${c.symbol} ${c.code}'),
                                    ))
                                .toList(),
                            onChanged: (v) => setDialogState(
                                () => currency = v ?? currency),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      value: remindersEnabled,
                      onChanged: (v) =>
                          setDialogState(() => remindersEnabled = v),
                      title: const Text('Email reminders'),
                      subtitle: const Text('10 and 5 days before each due date',
                          style: TextStyle(fontSize: 12)),
                    ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(ctx, true);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved != true) return;

    final payload = {
      'name': nameController.text.trim(),
      'dueDay': dueDay,
      'last4': last4Controller.text.trim(),
      'amount': double.tryParse(amountController.text.trim()),
      'currency': currency,
      'remindersEnabled': remindersEnabled,
    };

    try {
      final api = ref.read(apiClientProvider);
      if (card == null) {
        await api.post('/db/cards', data: payload);
      } else {
        await api.put('/db/cards/${card['id']}', data: payload);
      }
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(friendlyError(e, fallback: 'Could not save card.'))),
      );
    }
  }

  Future<void> _delete(Map<String, dynamic> card) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove card'),
        content: Text('Stop tracking ${card['name']} and its reminders?'),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.errorColor),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await ref.read(apiClientProvider).delete('/db/cards/${card['id']}');
      await _load();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text(friendlyError(e, fallback: 'Could not remove card.'))),
      );
    }
  }

  String _dueLabel(Map<String, dynamic> card) {
    final days = (card['daysUntilDue'] as num?)?.toInt();
    if (days == null) return '';
    if (days == 0) return 'Due today';
    if (days == 1) return 'Due tomorrow';
    return 'Due in $days days';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Credit Card Bills'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _edit(),
        child: const Icon(Icons.add),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (_cards.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 64),
                      child: Column(
                        children: [
                          Icon(Icons.credit_card,
                              size: 48, color: AppTheme.textSecondary),
                          SizedBox(height: 16),
                          Text(
                            'No cards yet',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                          SizedBox(height: 8),
                          Padding(
                            padding: EdgeInsets.symmetric(horizontal: 32),
                            child: Text(
                              'Add a card\'s bill date and we\'ll email you 10 '
                              'and 5 days before it\'s due. We only store the '
                              'name, the due day, and the last four digits.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  color: AppTheme.textSecondary, fontSize: 13),
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    ..._cards.map((card) {
                      final days =
                          (card['daysUntilDue'] as num?)?.toInt() ?? 99;
                      final soon = days <= 5;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          onTap: () => _edit(card: card),
                          leading: CircleAvatar(
                            backgroundColor:
                                (soon ? AppTheme.errorColor : AppTheme.primaryColor)
                                    .withValues(alpha: 0.15),
                            child: Icon(Icons.credit_card,
                                color: soon
                                    ? AppTheme.errorColor
                                    : AppTheme.primaryColor,
                                size: 20),
                          ),
                          title: Text(
                            card['last4']?.toString().isNotEmpty == true
                                ? '${card['name']} ••${card['last4']}'
                                : '${card['name']}',
                            style:
                                const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            card['remindersEnabled'] == false
                                ? '${_dueLabel(card)} • reminders off'
                                : _dueLabel(card),
                            style: TextStyle(
                              color: soon
                                  ? AppTheme.errorColor
                                  : AppTheme.textSecondary,
                              fontSize: 12,
                            ),
                          ),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, size: 20),
                            onPressed: () => _delete(card),
                          ),
                        ),
                      );
                    }),
                ],
              ),
            ),
    );
  }
}
