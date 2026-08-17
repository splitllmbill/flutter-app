import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/constants/currencies.dart';
import '../../../core/providers.dart';
import '../../../core/services/receipt_scanner.dart';
import '../../../core/utils/app_theme.dart';
import '../../../core/utils/helpers.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/widgets/fx_rates_editor.dart';

class ShareBillScreen extends ConsumerStatefulWidget {
  /// Split context: 'event' (group expense) or 'friend'. Null = ad-hoc split
  /// with people added by email.
  final String? contextType;
  final String? contextId;
  final String? expenseId;
  const ShareBillScreen({
    super.key,
    this.contextType,
    this.contextId,
    this.expenseId,
  });

  @override
  ConsumerState<ShareBillScreen> createState() => _ShareBillScreenState();
}

class _ShareBillScreenState extends ConsumerState<ShareBillScreen> {
  /// Backend expense type: an event context is a "group" expense; everything
  /// else settles between friends.
  String get _expenseType => widget.contextType == 'event' ? 'group' : 'friend';
  bool get _isEditing => widget.expenseId != null;

  String _idOf(Map<String, dynamic> u) =>
      (u['id'] ?? u['_id'])?.toString() ?? '';

  final _formKey = GlobalKey<FormState>();
  final _titleController = TextEditingController();
  final _amountController = TextEditingController();
  String _splitType = 'equal';
  String _selectedCategory = 'General';
  String _currency = Currencies.defaultCode;

  /// Currency this split is stored in — the group's, or the user's default.
  String _baseCurrency = Currencies.defaultCode;
  final _fxRateController = TextEditingController();
  bool _hasKnownRate = true;
  String? _date;
  Map<String, dynamic>? _me;
  String? _selectedPaidBy;
  final List<Map<String, dynamic>> _users = [];
  // Event expenses start with every member selected, but an equal split may be
  // shared with only the people who took part in this particular expense.
  final Set<String> _equalSplitUserIds = {};
  final Map<String, double> _customAmounts = {};
  final Map<String, double> _percentages = {};
  bool _isLoading = false;
  bool _isScanning = false;

  /// True until the group's members and currency have arrived. The screen used
  /// to build immediately with an empty member list and fill it in a moment
  /// later, which is not just ugly — someone quick could set up a split
  /// against the wrong set of people.
  bool _isPreparing = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    try {
      await _loadAccount();
      if (widget.contextType != null && widget.contextId != null) {
        await _loadContextUsers();
        await _loadEventCurrency();
      }
      if (_isEditing) await _loadExistingExpense();
    } finally {
      if (mounted) setState(() => _isPreparing = false);
    }
  }

  Future<void> _loadAccount() async {
    try {
      final api = ref.read(apiClientProvider);
      final response = await api.get('/db/user/account');
      if (mounted) {
        setState(() {
          _me = Map<String, dynamic>.from(response.data);
          _baseCurrency = _me?['defaultCurrency'] ?? Currencies.defaultCode;
          _currency = _baseCurrency;
          _selectedPaidBy ??= _idOf(_me!);
          // The payer splits the bill with the members, so they're part of it
          if (!_users.any((u) => _idOf(u) == _me?['id'])) {
            _users.insert(0, _me!);
            _equalSplitUserIds.add(_idOf(_me!));
          }
        });
      }
    } catch (_) {}
  }

  /// A group expense is stored in the group's currency, not the user's.
  Future<void> _loadEventCurrency() async {
    if (widget.contextType != 'event') return;
    try {
      final res = await ref
          .read(apiClientProvider)
          .get('/db/event/${widget.contextId}');
      if (!mounted) return;
      setState(() {
        _baseCurrency = res.data['currency'] ?? _baseCurrency;
        _currency = _baseCurrency;
      });
    } catch (_) {}
  }

  Future<void> _refreshFxRate() async {
    if (_currency == _baseCurrency) {
      setState(() {
        _hasKnownRate = true;
        _fxRateController.clear();
      });
      return;
    }
    final lookup = await fetchFxRate(
      ref.read(apiClientProvider),
      from: _currency,
      to: _baseCurrency,
      eventId: widget.contextType == 'event' ? widget.contextId : null,
    );
    if (!mounted) return;
    setState(() {
      _hasKnownRate = lookup.known;
      if (lookup.known) _fxRateController.text = '${lookup.rate}';
    });
  }

  /// Preload the members of the event/friend context so the split starts with
  /// the right people instead of an empty list.
  Future<void> _loadContextUsers() async {
    try {
      final api = ref.read(apiClientProvider);
      final res =
          await api.get('/db/${widget.contextType}/${widget.contextId}/users');
      final data = res.data;
      if (data is List && mounted) {
        setState(() {
          for (final u in data) {
            final m = Map<String, dynamic>.from(u as Map);
            final id = _idOf(m);
            if (id.isEmpty) continue;
            if (!_users.any((x) => _idOf(x) == id)) {
              _users.add(m);
              _equalSplitUserIds.add(id);
            }
          }
        });
      }
    } catch (_) {}
  }

  Future<void> _scanReceipt() async {
    setState(() => _isScanning = true);
    try {
      final receipt = await pickAndScanReceipt(ref);
      if (receipt == null) return;
      setState(() {
        if (receipt.name != null) _titleController.text = receipt.name!;
        if (receipt.amount != null) {
          _amountController.text = receipt.amount.toString();
        }
        if (receipt.currency != null &&
            Currencies.all.any((c) => c.code == receipt.currency)) {
          _currency = receipt.currency!;
        }
        if (receipt.date != null) _date = receipt.date;
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content:
                  Text(friendlyError(e, fallback: 'Could not read receipt.'))),
        );
      }
    } finally {
      if (mounted) setState(() => _isScanning = false);
    }
  }

  /// Shared expenses need their own edit path so their shares are sent back
  /// to the API rather than silently keeping an outdated split.
  Future<void> _loadExistingExpense() async {
    try {
      final response = await ref
          .read(apiClientProvider)
          .get('/db/expense/${widget.expenseId}');
      final data = Map<String, dynamic>.from(response.data as Map);
      final shares = data['shares'] is List ? data['shares'] as List : const [];
      final payShares =
          data['payShares'] is List ? data['payShares'] as List : const [];
      final shareAmounts = <String, double>{};
      for (final rawShare in shares) {
        if (rawShare is! Map) continue;
        final share = Map<String, dynamic>.from(rawShare);
        final userId = share['userId']?.toString();
        if (userId == null) continue;
        shareAmounts[userId] = (share['amount'] as num?)?.toDouble() ?? 0;
      }
      final amounts =
          shareAmounts.values.where((amount) => amount > 0).toList();
      final isEqual = amounts.isNotEmpty &&
          amounts.every((amount) => (amount - amounts.first).abs() < 0.01);
      if (!mounted) return;
      setState(() {
        _titleController.text = data['expenseName']?.toString() ?? '';
        _amountController.text = (data['amount'] ?? '').toString();
        _selectedCategory = data['category']?.toString() ?? 'General';
        _currency = data['currency']?.toString() ?? _currency;
        _baseCurrency = data['baseCurrency']?.toString() ?? _baseCurrency;
        _date = data['date']?.toString();
        if (data['fxRate'] != null) {
          _fxRateController.text = '${data['fxRate']}';
        }
        _selectedPaidBy = payShares.isNotEmpty && payShares.first is Map
            ? (payShares.first as Map)['userId']?.toString()
            : _selectedPaidBy;
        _equalSplitUserIds
          ..clear()
          ..addAll(shareAmounts.keys);
        _customAmounts
          ..clear()
          ..addAll(shareAmounts);
        _splitType = isEqual ? 'equal' : 'custom';
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not load this expense to edit')),
        );
      }
    }
  }

  final _categories = [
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
  void dispose() {
    _titleController.dispose();
    _amountController.dispose();
    _fxRateController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> get _equalSplitUsers =>
      _users.where((user) => _equalSplitUserIds.contains(_idOf(user))).toList();

  double get _totalAmount =>
      double.tryParse(_amountController.text.trim()) ?? 0;

  double get _customAmountTotal => _users.fold<double>(
      0, (sum, user) => sum + (_customAmounts[_idOf(user)] ?? 0));

  double get _customAmountRemaining => _totalAmount - _customAmountTotal;

  DateTime get _paymentDate => DateTime.tryParse(_date ?? '') ?? DateTime.now();

  Future<void> _pickPaymentDate() async {
    final selected = await showDatePicker(
      context: context,
      initialDate: _paymentDate,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (selected != null && mounted) {
      setState(() => _date = selected.toIso8601String());
    }
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    if (_users.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please add members to split with')),
      );
      return;
    }

    final totalAmount = double.parse(_amountController.text.trim());
    final splitUsers = _splitType == 'equal' && widget.contextType == 'event'
        ? _equalSplitUsers
        : _users;
    if (splitUsers.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Select at least one person to split with')),
      );
      return;
    }

    // Shares must reconcile with the total or the backend rejects the expense
    // with a generic error; validate up front with a clear message.
    if (_splitType == 'percentage') {
      final sumPct =
          _users.fold<double>(0, (a, u) => a + (_percentages[_idOf(u)] ?? 0));
      if ((sumPct - 100).abs() > 0.5) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'Percentages must add up to 100% (currently ${sumPct.toStringAsFixed(0)}%)')));
        return;
      }
    } else if (_splitType == 'custom') {
      final sumAmt =
          _users.fold<double>(0, (a, u) => a + (_customAmounts[_idOf(u)] ?? 0));
      if ((sumAmt - totalAmount).abs() > 1) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: Text(
                'Split amounts must add up to the total (${Currencies.symbolFor(_currency)}${totalAmount.toStringAsFixed(2)})')));
        return;
      }
    }

    setState(() => _isLoading = true);
    try {
      final api = ref.read(apiClientProvider);
      final eventId = widget.contextType == 'event' ? widget.contextId : null;

      List<Map<String, dynamic>> shares;
      if (_splitType == 'equal') {
        final perPerson = totalAmount / splitUsers.length;
        shares = splitUsers.map((u) {
          return {'userId': _idOf(u), 'amount': perPerson};
        }).toList();
      } else if (_splitType == 'percentage') {
        shares = _users.map((u) {
          final pct = _percentages[_idOf(u)] ?? 0;
          return {
            'userId': _idOf(u),
            'amount': totalAmount * pct / 100,
            'percentage': pct,
          };
        }).toList();
      } else {
        shares = _users.map((u) {
          final amt = _customAmounts[_idOf(u)] ?? 0;
          return {'userId': _idOf(u), 'amount': amt};
        }).toList();
      }

      if (eventId != null) {
        for (final s in shares) {
          s['eventId'] = eventId;
        }
      }

      final paidBy = _selectedPaidBy;
      if (paidBy == null || paidBy.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Select who paid for this bill')),
        );
        return;
      }
      final payload = {
        'expenseName': _titleController.text.trim(),
        'amount': totalAmount,
        'category': _selectedCategory,
        'currency': _currency,
        if (_currency != _baseCurrency &&
            double.tryParse(_fxRateController.text.trim()) != null)
          'fxRate': double.parse(_fxRateController.text.trim()),
        'shares': shares,
        'payShares': [
          {'userId': paidBy, 'amount': totalAmount}
        ],
        'type': _expenseType,
        if (eventId != null) 'eventId': eventId,
        'date': _date ?? DateTime.now().toIso8601String(),
      };
      if (_isEditing) {
        await api.put('/db/expense/${widget.expenseId}', data: payload);
      } else {
        await api.post('/db/expense', data: payload);
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
                _isEditing ? 'Expense updated!' : 'Bill shared successfully!'),
            backgroundColor: AppTheme.successColor,
          ),
        );
        context.pop(true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to share bill')),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _addMemberByEmail() async {
    final emailController = TextEditingController();
    final nameController = TextEditingController();

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Add Member'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email Address'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'Name (Optional)'),
            ),
            const SizedBox(height: 16),
            const Text(
              'If this person is not registered, they will be invited. You can still share this expense with them.',
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Add')),
        ],
      ),
    );

    if (confirm == true && emailController.text.isNotEmpty) {
      setState(() => _isLoading = true);
      try {
        final api = ref.read(apiClientProvider);
        final res = await api.post('/db/user/phantom', data: {
          'email': emailController.text.trim(),
          'name': nameController.text.trim(),
        });

        final user = res.data;
        if (!_users
            .any((u) => (u['id'] ?? u['_id']) == (user['id'] ?? user['_id']))) {
          setState(() {
            _users.add(user);
            _equalSplitUserIds.add(_idOf(user));
          });
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                  content: Text('Member added!'),
                  backgroundColor: AppTheme.successColor),
            );
          }
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Failed to add member')),
          );
        }
      } finally {
        if (mounted) setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit shared expense' : 'Share Bill'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
      ),
      body: _isPreparing
          ? const _PreparingSplit()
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
                        OutlinedButton.icon(
                          onPressed: _isScanning ? null : _scanReceipt,
                          icon: _isScanning
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child:
                                      CircularProgressIndicator(strokeWidth: 2),
                                )
                              : const Icon(Icons.document_scanner_outlined),
                          label: Text(_isScanning
                              ? 'Reading receipt…'
                              : 'Scan a receipt'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                        const SizedBox(height: 20),
                        TextFormField(
                          controller: _titleController,
                          decoration: const InputDecoration(
                            labelText: 'Bill Title',
                            prefixIcon: Icon(Icons.receipt),
                          ),
                          validator: (v) =>
                              v == null || v.isEmpty ? 'Required' : null,
                        ),
                        const SizedBox(height: 16),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              flex: 3,
                              child: TextFormField(
                                controller: _amountController,
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                        decimal: true),
                                decoration: InputDecoration(
                                  labelText: 'Total Amount',
                                  prefixIcon: const Icon(Icons.payments),
                                  prefixText:
                                      '${Currencies.symbolFor(_currency)} ',
                                ),
                                validator: (v) {
                                  if (v == null || v.isEmpty) return 'Required';
                                  if (double.tryParse(v) == null) {
                                    return 'Invalid amount';
                                  }
                                  return null;
                                },
                                onChanged: (_) => setState(() {}),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              flex: 2,
                              child: DropdownButtonFormField<String>(
                                value: _currency,
                                decoration: const InputDecoration(
                                    labelText: 'Currency'),
                                dropdownColor: AppTheme.cardColor,
                                items: Currencies.all
                                    .map((c) => DropdownMenuItem(
                                          value: c.code,
                                          child: Text('${c.symbol} ${c.code}'),
                                        ))
                                    .toList(),
                                onChanged: (v) {
                                  setState(() =>
                                      _currency = v ?? Currencies.defaultCode);
                                  _refreshFxRate();
                                },
                              ),
                            ),
                          ],
                        ),
                        if (_currency != _baseCurrency) ...[
                          const SizedBox(height: 16),
                          FxRateField(
                            controller: _fxRateController,
                            currency: _currency,
                            baseCurrency: _baseCurrency,
                            hasKnownRate: _hasKnownRate,
                            amount:
                                double.tryParse(_amountController.text.trim()),
                            onChanged: () => setState(() {}),
                          ),
                        ],
                        const SizedBox(height: 16),
                        DropdownButtonFormField<String>(
                          value: _selectedCategory,
                          decoration: const InputDecoration(
                            labelText: 'Category',
                            prefixIcon: Icon(Icons.category),
                          ),
                          dropdownColor: AppTheme.cardColor,
                          items: _categories
                              .map((c) =>
                                  DropdownMenuItem(value: c, child: Text(c)))
                              .toList(),
                          onChanged: (v) => setState(
                              () => _selectedCategory = v ?? 'General'),
                        ),
                        const SizedBox(height: 24),

                        OutlinedButton.icon(
                          onPressed: _pickPaymentDate,
                          icon: const Icon(Icons.calendar_today_outlined),
                          label: Text(
                            'Payment date: ${MaterialLocalizations.of(context).formatMediumDate(_paymentDate)}',
                          ),
                          style: OutlinedButton.styleFrom(
                            alignment: Alignment.centerLeft,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16, vertical: 14),
                          ),
                        ),
                        const SizedBox(height: 24),

                        // Split type selector
                        const Text('Split Type',
                            style: TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w600)),
                        const SizedBox(height: 8),
                        SegmentedButton<String>(
                          segments: const [
                            ButtonSegment(
                                value: 'equal',
                                label: Text('Equal'),
                                icon: Icon(Icons.balance)),
                            ButtonSegment(
                                value: 'percentage',
                                label: Text('Percentage'),
                                icon: Icon(Icons.percent)),
                            ButtonSegment(
                                value: 'custom',
                                label: Text('Unequal'),
                                icon: Icon(Icons.tune)),
                          ],
                          selected: {_splitType},
                          onSelectionChanged: (val) =>
                              setState(() => _splitType = val.first),
                        ),
                        const SizedBox(height: 24),

                        if (_users.isNotEmpty) ...[
                          DropdownButtonFormField<String>(
                            value: _selectedPaidBy,
                            decoration: const InputDecoration(
                              labelText: 'Paid by',
                              prefixIcon: Icon(Icons.person),
                            ),
                            dropdownColor: AppTheme.cardColor,
                            items: _users
                                .map((user) => DropdownMenuItem(
                                      value: _idOf(user),
                                      child: Text(user['name'] ??
                                          user['email'] ??
                                          'Unknown'),
                                    ))
                                .toList(),
                            onChanged: (userId) =>
                                setState(() => _selectedPaidBy = userId),
                          ),
                          const SizedBox(height: 24),
                        ],

                        // An event bill does not always involve every event member.
                        // Let the payer choose its participants before calculating
                        // an equal share.
                        if (_splitType == 'equal' &&
                            widget.contextType == 'event' &&
                            _users.isNotEmpty) ...[
                          const Text('Divide equally among',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 4),
                          const Text(
                              'Choose the members included in this expense.',
                              style: TextStyle(color: AppTheme.textSecondary)),
                          Row(
                            children: [
                              TextButton(
                                onPressed: () => setState(() {
                                  _equalSplitUserIds
                                    ..clear()
                                    ..addAll(_users.map(_idOf));
                                }),
                                child: const Text('Select all'),
                              ),
                              TextButton(
                                onPressed: _equalSplitUserIds.isEmpty
                                    ? null
                                    : () => setState(_equalSplitUserIds.clear),
                                child: const Text('Clear'),
                              ),
                            ],
                          ),
                          ..._users.map((user) {
                            final userId = _idOf(user);
                            return CheckboxListTile(
                              value: _equalSplitUserIds.contains(userId),
                              onChanged: (selected) => setState(() {
                                if (selected ?? false) {
                                  _equalSplitUserIds.add(userId);
                                } else {
                                  _equalSplitUserIds.remove(userId);
                                }
                              }),
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              title: Text(
                                  user['name'] ?? user['email'] ?? 'Unknown'),
                            );
                          }),
                          if (_equalSplitUsers.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 16),
                              child: Text(
                                '${_equalSplitUsers.length} ${_equalSplitUsers.length == 1 ? 'person' : 'people'} • ${Currencies.symbolFor(_currency)}${(_totalAmount / _equalSplitUsers.length).toStringAsFixed(2)} each',
                                style: const TextStyle(
                                    color: AppTheme.textSecondary,
                                    fontWeight: FontWeight.w600),
                              ),
                            ),
                        ],

                        // The equal-event checklist above is already the full
                        // member list, so don't repeat it as non-interactive
                        // cards below.
                        if (_users.isNotEmpty &&
                            !(_splitType == 'equal' &&
                                widget.contextType == 'event')) ...[
                          const Text('Members',
                              style: TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 8),
                          ..._users.map((user) {
                            final userId = user['id']?.toString() ??
                                user['_id']?.toString() ??
                                '';
                            return Card(
                              margin: const EdgeInsets.only(bottom: 8),
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: AppTheme.primaryColor
                                      .withValues(alpha: 0.15),
                                  child: Text(
                                    AppUtils.getInitials(user['name'] ?? 'U'),
                                    style: const TextStyle(
                                        color: AppTheme.primaryColor,
                                        fontWeight: FontWeight.bold),
                                  ),
                                ),
                                title: Text(
                                    user['name'] ?? user['email'] ?? 'Unknown'),
                                trailing: _splitType != 'equal'
                                    ? SizedBox(
                                        width: 100,
                                        child: TextFormField(
                                          keyboardType: const TextInputType
                                              .numberWithOptions(decimal: true),
                                          decoration: InputDecoration(
                                            suffixText:
                                                _splitType == 'percentage'
                                                    ? '%'
                                                    : Currencies.symbolFor(
                                                        _currency),
                                            isDense: true,
                                          ),
                                          initialValue: _splitType ==
                                                  'percentage'
                                              ? (_percentages[userId] ?? 0)
                                                  .toString()
                                              : (_customAmounts[userId] ?? 0)
                                                  .toString(),
                                          onChanged: (v) {
                                            final val = double.tryParse(v) ?? 0;
                                            setState(() {
                                              if (_splitType == 'percentage') {
                                                _percentages[userId] = val;
                                              } else {
                                                _customAmounts[userId] = val;
                                              }
                                            });
                                          },
                                        ),
                                      )
                                    : null,
                              ),
                            );
                          }),
                        ],

                        if (_splitType == 'custom' && _users.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Builder(builder: (context) {
                            final remaining = _customAmountRemaining;
                            final isBalanced = remaining.abs() <= 0.01;
                            final isOver = remaining < -0.01;
                            final label = isBalanced
                                ? 'All assigned'
                                : isOver
                                    ? '${Currencies.symbolFor(_currency)}${(-remaining).toStringAsFixed(2)} over total'
                                    : '${Currencies.symbolFor(_currency)}${remaining.toStringAsFixed(2)} left to assign';
                            return Text(
                              label,
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                color: isBalanced
                                    ? AppTheme.successColor
                                    : isOver
                                        ? Theme.of(context).colorScheme.error
                                        : AppTheme.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            );
                          }),
                        ],

                        const SizedBox(height: 16),
                        OutlinedButton.icon(
                          onPressed: _addMemberByEmail,
                          icon: const Icon(Icons.person_add),
                          label: const Text('Add Member by Email'),
                        ),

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
                                : Text(_isEditing
                                    ? 'Update Expense'
                                    : 'Share Bill'),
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

/// Shown while the group's members are on their way. Naming what is being
/// waited for beats a bare spinner: this screen is unusable without the member
/// list, and saying so is the difference between "slow" and "broken".
class _PreparingSplit extends StatelessWidget {
  const _PreparingSplit();

  @override
  Widget build(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          CircularProgressIndicator(),
          SizedBox(height: 12),
          Text(
            'Loading the members…',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
          ),
        ],
      ),
    );
  }
}
