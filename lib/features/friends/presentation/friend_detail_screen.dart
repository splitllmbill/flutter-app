import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/providers.dart';
import '../../../core/models/expense_model.dart';
import '../../../core/utils/app_theme.dart';
import '../../../core/utils/helpers.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/error_messages.dart';

class FriendDetailScreen extends ConsumerStatefulWidget {
  final String friendId;
  const FriendDetailScreen({super.key, required this.friendId});

  @override
  ConsumerState<FriendDetailScreen> createState() => _FriendDetailScreenState();
}

class _FriendDetailScreenState extends ConsumerState<FriendDetailScreen> {
  Map<String, dynamic>? _friendData;
  List<ExpenseModel> _expenses = [];
  List<Map<String, dynamic>> _rawExpenses = [];
  List<Map<String, dynamic>> _pendingSettlements = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final api = ref.read(apiClientProvider);
      final results = await Future.wait([
        api.get('/db/user/expense/friend/${widget.friendId}'),
        api.get('/db/settlements'),
      ]);
      final data = results[0].data;
      final settlements = results[1].data;
      setState(() {
        _friendData = data;
        final expList = data['expenses'] ?? [];
        _rawExpenses = asMapList(expList);
        _expenses =
            _rawExpenses.map<ExpenseModel>(ExpenseModel.fromJson).toList();
        _pendingSettlements = asMapList(settlements)
            .where((s) =>
                s['payerId'] == widget.friendId ||
                s['payeeId'] == widget.friendId)
            .toList();
        _isLoading = false;
      });
    } catch (e) {
      setState(() => _isLoading = false);
    }
  }

  /// Start a settle-up.
  ///
  /// The wording differs by direction because the outcome does: if you owe the
  /// money you can only *claim* to have paid it, and your friend confirms. If
  /// you are the one owed, your click is the confirmation — nobody else could
  /// dispute receiving it — so it completes straight away.
  Future<void> _settleUp({required bool youOwe}) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(youOwe ? 'Mark as paid' : 'Settle up'),
        content: Text(
          youOwe
              ? 'We\'ll let them know you\'ve paid. The balance clears once '
                  'they confirm they received it.'
              : 'This records that they\'ve paid you and clears the balance. '
                  'You\'ll both get an email.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(youOwe ? 'I\'ve paid' : 'Settle'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      final res = await ref.read(apiClientProvider).post(
            '/db/user/expense/friend/${widget.friendId}/settleup',
          );
      if (!mounted) return;
      final data = Map<String, dynamic>.from(res.data);
      final pending = data['status'] == 'pending';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(data['message']?.toString() ?? 'Settled up!'),
          backgroundColor:
              data['success'] == 'true' && !pending ? AppTheme.successColor : null,
        ),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(friendlyError(e, fallback: 'Failed to settle.'))),
      );
    }
  }

  Future<void> _respondToSettlement(String id, {required bool accept}) async {
    try {
      await ref
          .read(apiClientProvider)
          .post('/db/settlements/$id/${accept ? 'confirm' : 'reject'}');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(accept ? 'Confirmed — settled up!' : 'Declined.'),
          backgroundColor: accept ? AppTheme.successColor : null,
        ),
      );
      _loadData();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text(friendlyError(e, fallback: 'Could not update that.'))),
      );
    }
  }

  /// Banner for a settle-up that hasn't completed: either theirs to confirm,
  /// or ours waiting on them.
  Widget _buildPendingSettlement(Map<String, dynamic> settlement) {
    final awaitingYou = settlement['awaitingYou'] == true;
    final amount = AppUtils.formatCurrency(
      (settlement['amount'] ?? 0).toDouble(),
      currency: settlement['currency'] as String?,
    );
    final payerName = settlement['payerName'] ?? 'Your friend';

    return Card(
      margin: const EdgeInsets.only(bottom: 16),
      color: AppTheme.primaryColor.withValues(alpha: 0.08),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.hourglass_top,
                    size: 18, color: AppTheme.primaryColor),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    awaitingYou
                        ? '$payerName says they paid you $amount'
                        : 'Waiting for confirmation of your $amount payment',
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              awaitingYou
                  ? 'Your balance stays as it is until you confirm you received it.'
                  : 'They\'ll get an email asking them to confirm. Nothing has '
                      'moved yet.',
              style: const TextStyle(
                  color: AppTheme.textSecondary, fontSize: 12),
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => _respondToSettlement(
                      settlement['id'] as String,
                      accept: false),
                  style: TextButton.styleFrom(
                      foregroundColor: AppTheme.errorColor),
                  child: Text(awaitingYou ? 'Not received' : 'Cancel it'),
                ),
                if (awaitingYou) ...[
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () => _respondToSettlement(
                        settlement['id'] as String,
                        accept: true),
                    child: const Text('Confirm received'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // Backend: overallOweAmount (absolute) + overallWhoOwes + currency
    final oweAmount =
        (_friendData?['overallOweAmount'] ?? _friendData?['balance'] ?? 0)
            .toDouble();
    final balance =
        _friendData?['overallWhoOwes'] == 'user' ? -oweAmount : oweAmount;
    final currency = _friendData?['currency'] as String?;
    final friendName =
        _friendData?['name'] ?? _friendData?['friendName'] ?? 'Friend';

    return Scaffold(
      appBar: AppBar(
        title: Text(friendName),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.go('/friends'),
        ),
        actions: [
          // Hidden while a settle-up is already waiting: the banner below is
          // the only sensible next action then.
          if (balance != 0 && _pendingSettlements.isEmpty)
            TextButton.icon(
              onPressed: () => _settleUp(youOwe: balance < 0),
              icon: const Icon(Icons.handshake, size: 18),
              label: Text(balance < 0 ? 'I\'ve paid' : 'Settle'),
            ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () async {
          final result =
              await context.push('/createExpense/friend/${widget.friendId}');
          if (result == true) {
            _loadData();
          }
        },
        child: const Icon(Icons.add),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  ..._pendingSettlements.map(_buildPendingSettlement),

                  // Balance card
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      gradient: balance == 0
                          ? AppTheme.cardGradient
                          : balance > 0
                              ? const LinearGradient(colors: [
                                  Color(0xFF1B5E20),
                                  Color(0xFF2E7D32)
                                ])
                              : const LinearGradient(colors: [
                                  Color(0xFFB71C1C),
                                  Color(0xFFC62828)
                                ]),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        Text(
                          balance == 0
                              ? 'All Settled Up!'
                              : balance > 0
                                  ? '$friendName owes you'
                                  : 'You owe $friendName',
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8)),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          AppUtils.formatCurrency(balance.abs(),
                              currency: currency),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),

                  // Shared expenses
                  const Text(
                    'Shared Expenses',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 12),
                  if (_expenses.isEmpty)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Text('No shared expenses yet',
                            style: TextStyle(color: AppTheme.textSecondary)),
                      ),
                    )
                  else
                    ..._expenses.asMap().entries.map((entry) {
                      final expense = entry.value;
                      final raw = _rawExpenses.length > entry.key
                          ? _rawExpenses[entry.key]
                          : const <String, dynamic>{};
                      final summary = raw['user_summary'] ?? {};
                      final oweAmount =
                          (summary['oweAmount'] ?? expense.amount).toDouble();
                      final owedToUser = summary['owePerson'] == 'friend';
                      return Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          onTap: () => context.push('/expense/${expense.id}'),
                          leading: CircleAvatar(
                            backgroundColor:
                                AppTheme.primaryColor.withValues(alpha: 0.15),
                            child: const Icon(Icons.receipt,
                                color: AppTheme.primaryColor, size: 20),
                          ),
                          title: Text(expense.title,
                              style:
                                  const TextStyle(fontWeight: FontWeight.w600)),
                          subtitle: Text(
                            AppDateUtils.formatDateString(expense.date ?? ''),
                            style: const TextStyle(
                                color: AppTheme.textSecondary, fontSize: 12),
                          ),
                          trailing: Text(
                            AppUtils.formatCurrency(oweAmount,
                                currency: currency),
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: owedToUser
                                  ? AppTheme.successColor
                                  : AppTheme.errorColor,
                            ),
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
