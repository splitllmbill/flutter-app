import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers.dart';
import '../../../core/models/expense_model.dart';
import '../../../core/utils/app_theme.dart';
import '../../../core/utils/helpers.dart';
import '../../../core/utils/date_utils.dart';

class EventDetailScreen extends ConsumerStatefulWidget {
  final String eventId;
  const EventDetailScreen({super.key, required this.eventId});

  @override
  ConsumerState<EventDetailScreen> createState() => _EventDetailScreenState();
}

class _EventDetailScreenState extends ConsumerState<EventDetailScreen>
    with SingleTickerProviderStateMixin {
  Map<String, dynamic>? _event;
  List<ExpenseModel> _expenses = [];
  Map<String, dynamic>? _dues;
  Map<String, dynamic>? _summary;
  bool _isLoading = true;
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

      setState(() {
        _event = results[0].data;
        final expList = results[1].data is List
            ? results[1].data
            : (results[1].data['expenses'] ?? []);
        _expenses =
            expList.map<ExpenseModel>((e) => ExpenseModel.fromJson(e)).toList();
        _dues = results[2].data;
        _summary = results[3].data;
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteEvent({bool force = false}) async {
    if (!force) {
      final count = _expenses.length;
      final confirm = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Delete Event'),
          content: Text(
            count == 0
                ? 'Are you sure you want to delete this event?'
                : 'Deleting this group also deletes its $count '
                    'transaction${count == 1 ? '' : 's'}. Are you sure?',
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel')),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: TextButton.styleFrom(foregroundColor: AppTheme.errorColor),
              child: const Text('Delete'),
            ),
          ],
        ),
      );
      if (confirm != true) return;
    }

    try {
      await ref.read(apiClientProvider).delete(
            '/db/event/${widget.eventId}',
            queryParameters: force ? {'force': 'true'} : null,
          );
      if (mounted) context.go('/events');
    } on DioException catch (e) {
      // The backend refuses while money is still owed inside the group, and
      // names who owes whom. Showing that beats "failed to delete" — and if
      // this is your own group, you can still insist.
      final detail =
          e.response?.data is Map ? e.response!.data['detail'] : null;
      if (e.response?.statusCode == 409 &&
          detail is Map &&
          detail['code'] == 'event_has_unsettled_dues') {
        if (!mounted) return;
        final anyway = await _confirmUnsettledDelete(
          Map<String, dynamic>.from(detail),
        );
        if (anyway == true) await _deleteEvent(force: true);
        return;
      }
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              detail is Map
                  ? '${detail['message'] ?? 'Failed to delete event'}'
                  : 'Failed to delete event',
            ),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Failed to delete event')),
        );
      }
    }
  }

  /// Explains what is still outstanding, and offers the override to whoever
  /// created the group. Deleting anyway destroys the record of who owed whom,
  /// so the wording says that rather than presenting it as a normal action.
  Future<bool?> _confirmUnsettledDelete(Map<String, dynamic> detail) {
    final outstanding = (detail['outstanding'] as List?) ?? const [];
    final canForce = detail['canForce'] == true;

    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Balances not settled'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
                '${detail['message'] ?? 'This group still has unsettled balances.'}'),
            const SizedBox(height: 12),
            for (final row in outstanding.take(5))
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  '${row['debtor']} owes ${row['creditor']} '
                  '${AppUtils.formatCurrency(
                    ((row['amount'] as num?) ?? 0).toDouble(),
                    currency: _event?['currency'] as String?,
                  )}',
                  style: const TextStyle(color: AppTheme.textSecondary),
                ),
              ),
            if (outstanding.length > 5)
              Text('…and ${outstanding.length - 5} more',
                  style: const TextStyle(color: AppTheme.textSecondary)),
            if (canForce) ...[
              const SizedBox(height: 12),
              const Text(
                'You created this group, so you can delete it anyway — the '
                'record of who owed whom goes with it.',
                style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(canForce ? 'Cancel' : 'OK')),
          if (canForce)
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: TextButton.styleFrom(foregroundColor: AppTheme.errorColor),
              child: const Text('Delete anyway'),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        // The backend field is `eventName`; the other two never existed, so
        // every group's header read "Event".
        title: Text(_event?['eventName'] ??
            _event?['title'] ??
            _event?['name'] ??
            'Event'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/events'),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.edit_outlined),
            onPressed: () async {
              final result =
                  await context.push('/event/${widget.eventId}/edit');
              if (result == true) {
                _loadData();
              }
            },
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.file_download_outlined),
            tooltip: 'Import expenses',
            onSelected: (source) async {
              final route = source == 'ai'
                  ? '/event/${widget.eventId}/bulk-add'
                  : '/event/${widget.eventId}/import';
              final result = await context.push(route);
              if (result == true) _loadData();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(
                value: 'ai',
                child: ListTile(
                  leading: Icon(Icons.auto_awesome_outlined),
                  title: Text('AI/chatbot JSON'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
              // Re-importing adds only rows this group has not already seen.
              PopupMenuItem(
                value: 'splitwise',
                child: ListTile(
                  leading: Icon(Icons.table_view_outlined),
                  title: Text('Splitwise export'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            ],
          ),
          IconButton(
            icon: const Icon(Icons.autorenew),
            tooltip: 'Add a subscription',
            onPressed: () async {
              // Group subscriptions split across whoever is in the group when
              // they charge, so this is the natural place to start one.
              final added = await context
                  .push('/recurring/new?eventId=${widget.eventId}');
              if (added == true) _loadData();
            },
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            onPressed: _deleteEvent,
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
          final result =
              await context.push('/createExpense/event/${widget.eventId}');
          if (result == true) {
            _loadData();
          }
        },
        child: const Icon(Icons.add),
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                _buildExpensesList(),
                _buildBalances(),
                _buildTotals(),
              ],
            ),
    );
  }

  Widget _buildExpensesList() {
    if (_expenses.isEmpty) {
      return const Center(
        child: Text('No expenses yet',
            style: TextStyle(color: AppTheme.textSecondary)),
      );
    }

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView.builder(
        // Keep the final amount and row tap target above the floating add
        // button, especially on short phone screens.
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 104),
        itemCount: _expenses.length,
        itemBuilder: (context, index) {
          final expense = _expenses[index];
          return Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              onTap: () async {
                final result = await context.push('/expense/${expense.id}');
                if (result == true) {
                  _loadData();
                }
              },
              leading: CircleAvatar(
                backgroundColor: AppTheme.primaryColor.withValues(alpha: 0.15),
                child: Icon(
                  _getCategoryIcon(expense.category),
                  color: AppTheme.primaryColor,
                  size: 20,
                ),
              ),
              title: Text(expense.title,
                  style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text(
                '${expense.paidByName ?? 'Unknown'} • ${AppDateUtils.formatDateString(expense.date ?? '')}',
                style: const TextStyle(
                    color: AppTheme.textSecondary, fontSize: 12),
              ),
              trailing: Text(
                AppUtils.formatCurrency(expense.amount,
                    currency: expense.currency ?? _event?['currency']),
                style:
                    const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ),
          );
        },
      ),
    );
  }

  /// Where the money went, as opposed to who owes whom.
  ///
  /// "Paid" is what someone put on the table, "spend" is what the bills
  /// actually cost them, and "net" is the difference — the Balances tab next
  /// door answers a different question and a single number would blur them.
  Widget _buildTotals() {
    final summary = _summary;
    if (summary == null) {
      return const Center(
        child: Text('Totals unavailable',
            style: TextStyle(color: AppTheme.textSecondary)),
      );
    }

    final currency = '${summary['currency'] ?? ''}';
    final members = (summary['members'] as List?) ?? const [];
    final total = (summary['groupTotal'] as num?)?.toDouble() ?? 0;
    final count = summary['expenseCount'] ?? 0;

    String money(num? v) =>
        AppUtils.formatCurrency((v ?? 0).toDouble(), currency: currency);

    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  const Text('Group total',
                      style: TextStyle(color: AppTheme.textSecondary)),
                  const SizedBox(height: 6),
                  Text(
                    money(total),
                    style: const TextStyle(
                        fontSize: 30, fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '$count expense${count == 1 ? '' : 's'}',
                    style: const TextStyle(
                        fontSize: 12, color: AppTheme.textSecondary),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 8),
            child: Text('Per member',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ),
          if (members.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('No members yet',
                  style: TextStyle(color: AppTheme.textSecondary)),
            ),
          for (final member in members) _buildMemberTotal(member, money),
        ],
      ),
    );
  }

  Widget _buildMemberTotal(dynamic member, String Function(num?) money) {
    final net = (member['net'] as num?)?.toDouble() ?? 0;
    // Positive means the group still owes them; the sign is the whole point,
    // so it gets the colour rather than the amount alone.
    final isOwed = net > 0.005;
    final isSettled = net.abs() <= 0.005;
    final netColour = isSettled
        ? AppTheme.textSecondary
        : (isOwed ? AppTheme.successColor : AppTheme.errorColor);
    final settled = (member['settled'] as num?)?.toDouble() ?? 0;

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    member['isYou'] == true
                        ? '${member['name'] ?? 'Unknown'} (you)'
                        : '${member['name'] ?? 'Unknown'}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Text(
                  isSettled
                      ? 'settled up'
                      : (isOwed
                          ? 'is owed ${money(net)}'
                          : 'owes ${money(-net)}'),
                  style:
                      TextStyle(color: netColour, fontWeight: FontWeight.w600),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                _totalCell('Spent', money(member['spend'])),
                _totalCell('Paid', money(member['paid'])),
                if (settled.abs() > 0.005)
                  _totalCell(
                    settled > 0 ? 'Settled out' : 'Settled in',
                    money(settled.abs()),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _totalCell(String label, String value) {
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label,
              style:
                  const TextStyle(fontSize: 11, color: AppTheme.textSecondary)),
          const SizedBox(height: 2),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _buildBalances() {
    if (_dues == null) {
      return const Center(child: Text('No balance data'));
    }

    // Backend: isOwed = people who owe you (positive), inDebtTo = people you
    // owe (negative); amounts are in the event's currency.
    final currency = _dues!['currency'] ?? _event?['currency'];
    final balances = <Map<String, dynamic>>[
      ...((_dues!['isOwed'] as List?) ?? [])
          .map((e) => {...Map<String, dynamic>.from(e)}),
      ...((_dues!['inDebtTo'] as List?) ?? []).map((e) => {
            ...Map<String, dynamic>.from(e),
            'amount': -((e['amount'] ?? 0).toDouble()),
          }),
    ];
    if (balances.isEmpty) {
      return const Center(
        child: Text('All settled up!',
            style: TextStyle(color: AppTheme.textSecondary)),
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.all(16),
      // One extra row for the simplify notice, which explains why someone may
      // be asked to pay a person they never shared a bill with.
      itemCount: balances.length + (_dues!['simplifyDebts'] == true ? 1 : 0),
      itemBuilder: (context, index) {
        if (_dues!['simplifyDebts'] == true) {
          if (index == 0) {
            return Card(
              margin: const EdgeInsets.only(bottom: 12),
              color: AppTheme.primaryColor.withValues(alpha: 0.08),
              child: const ListTile(
                leading: Icon(Icons.call_merge, color: AppTheme.primaryColor),
                title: Text('Debts are simplified'),
                subtitle: Text(
                  'Balances are routed for the fewest transfers, so you may '
                  'owe someone you didn\'t share a bill with. Your total is '
                  'unchanged.',
                  style: TextStyle(fontSize: 12),
                ),
              ),
            );
          }
          index -= 1;
        }
        final item = balances[index];
        final amount = (item['amount'] ?? 0).toDouble();
        final isPositive = amount >= 0;

        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor:
                  (isPositive ? AppTheme.successColor : AppTheme.errorColor)
                      .withValues(alpha: 0.15),
              child: Icon(
                isPositive ? Icons.arrow_downward : Icons.arrow_upward,
                color: isPositive ? AppTheme.successColor : AppTheme.errorColor,
                size: 20,
              ),
            ),
            title: Text(item['name'] ?? item['userName'] ?? 'Unknown'),
            subtitle: Text(
              isPositive ? 'owes you' : 'you owe',
              style:
                  const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
            ),
            trailing: Text(
              AppUtils.formatCurrency(amount.abs(), currency: currency),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                color: isPositive ? AppTheme.successColor : AppTheme.errorColor,
              ),
            ),
          ),
        );
      },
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
