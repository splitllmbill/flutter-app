import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/models/money.dart';
import '../../../core/providers.dart';
import '../../../core/utils/app_theme.dart';
import '../../../core/utils/helpers.dart';
import '../../../core/utils/date_utils.dart';

/// A group: its expenses, who owes whom, and what everyone spent.
///
/// Expenses keep the currency they were paid in, so every amount here can be
/// read two ways — as it was paid, or converted into the group currency at the
/// viewer's own rates. The toggle at the top switches between them.
class EventDetailScreen extends ConsumerStatefulWidget {
  final String eventId;
  const EventDetailScreen({super.key, required this.eventId});

  @override
  ConsumerState<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends ConsumerState<EventDetailScreen>
    with SingleTickerProviderStateMixin {
  Map<String, dynamic>? _event;
  List<Map<String, dynamic>> _expenses = [];
  Map<String, dynamic>? _dues;
  Map<String, dynamic>? _summary;
  List<String> _currencies = [];
  bool _isLoading = true;

  /// False: everything in the group currency. True: as each bill was paid.
  bool _showAsPaid = false;

  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String get _groupCurrency =>
      (_event?['currency'] ?? _dues?['currency'] ?? '').toString();

  /// True once more than one currency is in play — the toggle is pointless
  /// before that, since both views would read identically.
  bool get _isMultiCurrency => _currencies.length > 1;

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final api = ref.read(apiClientProvider);
      final results = await Future.wait([
        api.get('/db/event/${widget.eventId}'),
        api.get('/db/event/${widget.eventId}/expenses'),
        api.get('/db/user/event/${widget.eventId}/dues'),
        api.get('/db/event/${widget.eventId}/summary'),
      ]);

      if (!mounted) return;
      setState(() {
        _event = Map<String, dynamic>.from(results[0].data);
        final expenseData = results[1].data;
        final rawExpenses = expenseData is List
            ? expenseData
            : (expenseData['expenses'] ?? []);
        _expenses = List<Map<String, dynamic>>.from(
          rawExpenses.map((e) => Map<String, dynamic>.from(e)),
        );
        _dues = Map<String, dynamic>.from(results[2].data);
        _summary = Map<String, dynamic>.from(results[3].data);
        _currencies = List<String>.from(
          (_summary?['currencies'] as List? ?? const []).map((c) => '$c'),
        );
        _isLoading = false;
      });
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteEvent() async {
    final count = _expenses.length;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete group'),
        content: Text(
          count == 0
              ? 'Delete this group? This cannot be undone.'
              : 'Deleting this group also deletes its $count '
                  'transaction${count == 1 ? '' : 's'}. This cannot be undone.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.errorColor),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await ref.read(apiClientProvider).delete('/db/event/${widget.eventId}');
      if (mounted) context.go('/events');
    } on DioException catch (e) {
      // The backend refuses to delete a group with unsettled balances and says
      // exactly who still owes whom — worth showing rather than swallowing.
      final detail = e.response?.data is Map
          ? '${e.response?.data['detail']}'
          : 'Failed to delete group';
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(detail),
          backgroundColor: AppTheme.errorColor,
          duration: const Duration(seconds: 6),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to delete group')),
        );
      }
    }
  }

  // ─── Join link ────────────────────────────────────────────────────────

  Future<void> _showJoinLink() async {
    Map<String, dynamic>? link;
    try {
      final response =
          await ref.read(apiClientProvider).get('/db/event/${widget.eventId}/join-link');
      link = Map<String, dynamic>.from(response.data);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not create an invite link')),
        );
      }
      return;
    }
    if (!mounted) return;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Invite to this group'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Anyone with this link can join the group — and if they were '
                'added by name or email already, they can claim that spot and '
                'take their balances with them.',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.primaryColor.withValues(alpha: 0.08),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: SelectableText(
                  link?['url'] ?? '',
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () async {
                try {
                  final response = await ref
                      .read(apiClientProvider)
                      .post('/db/event/${widget.eventId}/join-link/rotate');
                  setDialogState(
                      () => link = Map<String, dynamic>.from(response.data));
                } catch (_) {}
              },
              child: const Text('New link'),
            ),
            TextButton(
              onPressed: () {
                Clipboard.setData(ClipboardData(text: link?['url'] ?? ''));
                Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Invite link copied')),
                );
              },
              child: const Text('Copy link'),
            ),
          ],
        ),
      ),
    );
  }

  // ─── Personal conversion rates ────────────────────────────────────────

  Future<void> _showRatesEditor() async {
    Map<String, dynamic> settings;
    try {
      final response =
          await ref.read(apiClientProvider).get('/db/event/${widget.eventId}/rates');
      settings = Map<String, dynamic>.from(response.data);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not load conversion rates')),
        );
      }
      return;
    }

    final rows = List<Map<String, dynamic>>.from(
      (settings['rates'] as List? ?? const []).map((r) => Map<String, dynamic>.from(r)),
    );
    if (!mounted) return;
    if (rows.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Everything in this group is in one currency'),
        ),
      );
      return;
    }

    final base = settings['baseCurrency'] ?? _groupCurrency;
    final controllers = {
      for (final row in rows)
        row['currency'].toString(): TextEditingController(
          text: row['isCustom'] == true ? '${row['rate']}' : '',
        ),
    };

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Your conversion rates'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Set what a unit of each currency actually cost you in $base. '
                'These rates are yours alone — they change what you see, not '
                'what anyone else does. Leave one blank to use the market rate.',
                style: const TextStyle(
                    color: AppTheme.textSecondary, fontSize: 13),
              ),
              const SizedBox(height: 16),
              ...rows.map(
                (row) => Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: TextField(
                    controller: controllers[row['currency'].toString()],
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: '1 ${row['currency']} in $base',
                      hintText: 'Market: ${row['marketRate']}',
                      isDense: true,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    if (saved == true) {
      final payload = <String, double>{};
      controllers.forEach((currency, controller) {
        final value = double.tryParse(controller.text.trim());
        if (value != null && value > 0) payload[currency] = value;
      });
      try {
        await ref
            .read(apiClientProvider)
            .put('/db/event/${widget.eventId}/rates', data: {'rates': payload});
        await _loadData();
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not save your rates')),
          );
        }
      }
    }
    for (final controller in controllers.values) {
      controller.dispose();
    }
  }

  Future<void> _onMenuSelected(String action) async {
    switch (action) {
      case 'invite':
        await _showJoinLink();
        break;
      case 'rates':
        await _showRatesEditor();
        break;
      case 'import':
        final result = await context.push('/event/${widget.eventId}/import');
        if (result == true) _loadData();
        break;
      case 'edit':
        final result = await context.push('/event/${widget.eventId}/edit');
        if (result == true) _loadData();
        break;
      case 'delete':
        await _deleteEvent();
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(_event?['eventName'] ?? _event?['title'] ?? 'Event'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/events'),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.person_add_alt),
            tooltip: 'Invite link',
            onPressed: _showJoinLink,
          ),
          PopupMenuButton<String>(
            onSelected: _onMenuSelected,
            itemBuilder: (ctx) => [
              const PopupMenuItem(
                value: 'rates',
                child: ListTile(
                  leading: Icon(Icons.currency_exchange),
                  title: Text('Conversion rates'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: 'import',
                child: ListTile(
                  leading: Icon(Icons.upload_file),
                  title: Text('Import expenses'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: 'edit',
                child: ListTile(
                  leading: Icon(Icons.edit_outlined),
                  title: Text('Edit group'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              const PopupMenuItem(
                value: 'delete',
                child: ListTile(
                  leading: Icon(Icons.delete_outline, color: AppTheme.errorColor),
                  title: Text('Delete group'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppTheme.primaryColor,
          tabs: const [
            Tab(text: 'Expenses'),
            Tab(text: 'Balances'),
            Tab(text: 'Totals'),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final result = await context.push('/createExpense/event/${widget.eventId}');
          if (result == true) {
            _loadData();
          }
        },
        child: const Icon(Icons.add),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                if (_isMultiCurrency) _buildCurrencyToggle(),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildExpensesList(),
                      _buildBalances(),
                      _buildTotals(),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  /// Switches every amount on screen between the group currency and the
  /// currency each bill was actually paid in.
  Widget _buildCurrencyToggle() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          Expanded(
            child: SegmentedButton<bool>(
              segments: [
                ButtonSegment(
                  value: false,
                  label: Text('In $_groupCurrency'),
                  icon: const Icon(Icons.functions, size: 18),
                ),
                ButtonSegment(
                  value: true,
                  label: Text(_currencies.join(' · ')),
                  icon: const Icon(Icons.payments_outlined, size: 18),
                ),
              ],
              selected: {_showAsPaid},
              onSelectionChanged: (value) =>
                  setState(() => _showAsPaid = value.first),
            ),
          ),
        ],
      ),
    );
  }

  // ─── Expenses ─────────────────────────────────────────────────────────

  Widget _buildExpensesList() {
    if (_expenses.isEmpty) {
      return const Center(
        child: Text('No expenses yet', style: TextStyle(color: AppTheme.textSecondary)),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _expenses.length,
        itemBuilder: (context, index) {
          final expense = _expenses[index];
          final originalCurrency =
              (expense['originalCurrency'] ?? _groupCurrency).toString();
          final groupCurrency = (expense['currency'] ?? _groupCurrency).toString();
          final originalAmount = (expense['originalAmount'] ?? 0).toDouble();
          final convertedAmount = (expense['amount'] ?? 0).toDouble();
          final converted = originalCurrency != groupCurrency;

          // The headline follows the toggle; the other reading sits under it,
          // so a foreign-currency bill is never ambiguous.
          final primary = _showAsPaid
              ? AppUtils.formatCurrency(originalAmount, currency: originalCurrency)
              : AppUtils.formatCurrency(convertedAmount, currency: groupCurrency);
          final secondary = !converted
              ? null
              : _showAsPaid
                  ? '≈ ${AppUtils.formatCurrency(convertedAmount, currency: groupCurrency)}'
                  : 'paid ${AppUtils.formatCurrency(originalAmount, currency: originalCurrency)}';

          // Settling up is not spending: it gets its own look so it never
          // reads as another cost on the trip.
          final isSettlement = (expense['type'] ?? '').toString() == 'settle';
          final accent =
              isSettlement ? AppTheme.successColor : AppTheme.primaryColor;

          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            elevation: isSettlement ? 0 : null,
            color: isSettlement ? Colors.transparent : null,
            shape: isSettlement
                ? RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(color: accent.withValues(alpha: 0.35)),
                  )
                : null,
            child: ListTile(
              onTap: () async {
                final result = await context.push('/expense/${expense['expenseId']}');
                if (result == true) {
                  _loadData();
                }
              },
              leading: CircleAvatar(
                backgroundColor: accent.withValues(alpha: 0.15),
                child: Icon(
                  isSettlement
                      ? Icons.swap_horiz_rounded
                      : _getCategoryIcon(expense['category']?.toString()),
                  color: accent,
                  size: 20,
                ),
              ),
              title: Text(
                isSettlement
                    ? _settlementTitle(expense)
                    : (expense['expenseName'] ?? ''),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  fontStyle: isSettlement ? FontStyle.italic : null,
                ),
              ),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    [
                      if (isSettlement)
                        'Settlement'
                      else if ((expense['paidByName'] ?? '').toString().isNotEmpty)
                        '${expense['paidByName']} paid',
                      AppDateUtils.formatDateString(
                          expense['expenseDate']?.toString() ?? ''),
                    ].join(' • '),
                    style: const TextStyle(
                        color: AppTheme.textSecondary, fontSize: 12),
                  ),
                  if (!isSettlement) _buildExpenseShare(expense),
                ],
              ),
              trailing: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    primary,
                    style: TextStyle(
                      fontWeight:
                          isSettlement ? FontWeight.w500 : FontWeight.bold,
                      fontSize: 15,
                      color: isSettlement ? AppTheme.textSecondary : null,
                    ),
                  ),
                  if (secondary != null)
                    Text(secondary,
                        style: const TextStyle(
                            color: AppTheme.textSecondary, fontSize: 11)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// "Ann paid You" — who handed money to whom, which is all a settlement is.
  String _settlementTitle(Map<String, dynamic> expense) {
    final from = (expense['paidByName'] ?? '').toString();
    final to = (expense['paidToName'] ?? '').toString();
    if (from.isEmpty || to.isEmpty) {
      return expense['expenseName']?.toString() ?? 'Settlement';
    }
    return '$from paid $to';
  }

  /// "you lent ₹250" / "you owe $20" for a single expense.
  Widget _buildExpenseShare(Map<String, dynamic> expense) {
    final summary = expense['user_summary'];
    if (summary is! Map) return const SizedBox.shrink();

    final owePerson = summary['owePerson']?.toString() ?? 'friend';
    final amount = _showAsPaid
        ? (summary['oweAmount'] ?? 0).toDouble()
        : (summary['oweAmountConverted'] ?? summary['oweAmount'] ?? 0).toDouble();
    if (amount == 0) return const SizedBox.shrink();

    final currency = _showAsPaid
        ? (summary['oweCurrency'] ?? _groupCurrency).toString()
        : (expense['currency'] ?? _groupCurrency).toString();
    final youOwe = owePerson == 'user';

    return Text(
      '${youOwe ? 'you owe' : 'you lent'} '
      '${AppUtils.formatCurrency(amount, currency: currency)}',
      style: TextStyle(
        fontSize: 12,
        color: youOwe ? AppTheme.errorColor : AppTheme.successColor,
      ),
    );
  }

  // ─── Balances ─────────────────────────────────────────────────────────

  Widget _buildBalances() {
    if (_dues == null) {
      return const Center(child: Text('No balance data'));
    }

    // Backend: isOwed = people who owe you, inDebtTo = people you owe. Amounts
    // are converted into the group currency at this member's own rates, and
    // byCurrency holds the same position untouched, per currency.
    final entries = <Map<String, dynamic>>[
      ...((_dues!['isOwed'] as List?) ?? []).map((e) => {
            ...Map<String, dynamic>.from(e),
            'theyOweYou': true,
          }),
      ...((_dues!['inDebtTo'] as List?) ?? []).map((e) => {
            ...Map<String, dynamic>.from(e),
            'theyOweYou': false,
          }),
    ];

    if (entries.isEmpty) {
      return const Center(
        child: Text('All settled up!', style: TextStyle(color: AppTheme.textSecondary)),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          _buildBalanceHeader(),
          const SizedBox(height: 16),
          ...entries.map(_buildBalanceRow),
        ],
      ),
    );
  }

  Widget _buildBalanceHeader() {
    final owed = MoneyBag.fromJson(_dues?['totalOwedByCurrency']);
    final owing = MoneyBag.fromJson(_dues?['totalDebtByCurrency']);
    final totalOwed = (_dues?['totalOwed'] ?? 0).toDouble();
    final totalDebt = (_dues?['totalDebt'] ?? 0).toDouble();

    return Row(
      children: [
        Expanded(
          child: _buildTotalCard(
            label: 'You are owed',
            amount: totalOwed,
            bag: owed,
            color: AppTheme.successColor,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: _buildTotalCard(
            label: 'You owe',
            amount: totalDebt,
            bag: owing,
            color: AppTheme.errorColor,
          ),
        ),
      ],
    );
  }

  Widget _buildTotalCard({
    required String label,
    required double amount,
    required MoneyBag bag,
    required Color color,
  }) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label,
                style: const TextStyle(
                    color: AppTheme.textSecondary, fontSize: 12)),
            const SizedBox(height: 6),
            Text(
              _showAsPaid && bag.isNotEmpty
                  ? bag.format()
                  : AppUtils.formatCurrency(amount, currency: _groupCurrency),
              style: TextStyle(
                  fontSize: 18, fontWeight: FontWeight.bold, color: color),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBalanceRow(Map<String, dynamic> entry) {
    final theyOweYou = entry['theyOweYou'] == true;
    final amount = (entry['amount'] ?? 0).toDouble();
    // Positive entries in byCurrency are what you owe them.
    final bag = MoneyBag.fromJson(entry['byCurrency']);
    final color = theyOweYou ? AppTheme.successColor : AppTheme.errorColor;

    // A mixed position — owing dollars while being owed rupees — is the honest
    // picture, so it is spelled out rather than hidden behind one number.
    final mixed = bag.owing.isNotEmpty && bag.owed.isNotEmpty;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          child: Icon(
            theyOweYou ? Icons.arrow_downward : Icons.arrow_upward,
            color: color,
            size: 20,
          ),
        ),
        title: Text(entry['name'] ?? 'Unknown'),
        subtitle: Text(
          mixed
              ? 'owes you ${bag.owed.format()} • you owe ${bag.owing.format()}'
              : theyOweYou
                  ? 'owes you'
                  : 'you owe',
          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
        ),
        trailing: Text(
          _showAsPaid && bag.isNotEmpty && !mixed
              ? bag.absolute.format()
              : AppUtils.formatCurrency(amount, currency: _groupCurrency),
          style: TextStyle(fontWeight: FontWeight.bold, color: color),
        ),
      ),
    );
  }

  // ─── Totals ───────────────────────────────────────────────────────────

  Widget _buildTotals() {
    final summary = _summary;
    if (summary == null) {
      return const Center(child: Text('No totals yet'));
    }
    final members = List<Map<String, dynamic>>.from(
      (summary['members'] as List? ?? const [])
          .map((m) => Map<String, dynamic>.from(m)),
    );
    final totalBag = MoneyBag.fromJson(summary['totalByCurrency']);

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Total group spend',
                      style: TextStyle(
                          color: AppTheme.textSecondary, fontSize: 12)),
                  const SizedBox(height: 6),
                  Text(
                    _showAsPaid && totalBag.isNotEmpty
                        ? totalBag.format()
                        : AppUtils.formatCurrency(
                            (summary['total'] ?? 0).toDouble(),
                            currency: _groupCurrency),
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${summary['expenseCount'] ?? 0} expenses'
                    '${_isMultiCurrency ? ' • ${_currencies.join(', ')}' : ''}',
                    style: const TextStyle(
                        color: AppTheme.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text('Who spent what',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          const Text(
            'Spend is your own share of the bills; paid is what you put on the '
            'table.',
            style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 12),
          ...members.map(_buildMemberTotals),
        ],
      ),
    );
  }

  Widget _buildMemberTotals(Map<String, dynamic> member) {
    final spendBag = MoneyBag.fromJson(member['spendByCurrency']);
    final paidBag = MoneyBag.fromJson(member['paidByCurrency']);
    final net = (member['net'] ?? 0).toDouble();
    final isYou = member['isYou'] == true;

    String amount(double value, MoneyBag bag) =>
        _showAsPaid && bag.isNotEmpty
            ? bag.format()
            : AppUtils.formatCurrency(value, currency: _groupCurrency);

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 16,
                  backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.15),
                  child: Text(AppUtils.initial(member['name']?.toString()),
                      style: const TextStyle(fontSize: 13)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    isYou ? 'You' : (member['name'] ?? 'Unknown'),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                Text(
                  // Positive means the group owes them.
                  '${net >= 0 ? '+' : '-'}'
                  '${AppUtils.formatCurrency(net.abs(), currency: _groupCurrency)}',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color:
                        net >= 0 ? AppTheme.successColor : AppTheme.errorColor,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _buildStat('Spent',
                      amount((member['spend'] ?? 0).toDouble(), spendBag)),
                ),
                Expanded(
                  child: _buildStat(
                      'Paid', amount((member['paid'] ?? 0).toDouble(), paidBag)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label,
            style: const TextStyle(color: AppTheme.textSecondary, fontSize: 11)),
        const SizedBox(height: 2),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    );
  }

  IconData _getCategoryIcon(String? category) {
    switch (category?.toLowerCase()) {
      case 'food':
        return Icons.restaurant;
      case 'transport':
        return Icons.directions_car;
      case 'accommodation':
        return Icons.hotel;
      case 'shopping':
        return Icons.shopping_bag;
      case 'entertainment':
        return Icons.movie;
      default:
        return Icons.receipt;
    }
  }
}
