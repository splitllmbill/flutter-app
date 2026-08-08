import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/utils/app_theme.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/helpers.dart';

/// Subscriptions and anything else that repeats.
///
/// The server posts what has come due when this list is fetched, so opening
/// the screen is also what catches a schedule up. It reports how many it
/// posted, which is worth saying out loud — a list that silently grew by two
/// rows reads as a bug.
class RecurringScreen extends ConsumerStatefulWidget {
  const RecurringScreen({super.key});

  @override
  ConsumerState<RecurringScreen> createState() => _RecurringScreenState();
}

class _RecurringScreenState extends ConsumerState<RecurringScreen> {
  List<Map<String, dynamic>> _schedules = [];
  bool _isLoading = true;
  String? _error;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool announce = true}) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final response = await ref.read(apiClientProvider).get('/db/recurring');
      final data = Map<String, dynamic>.from(response.data);
      final posted = data['posted'] ?? 0;
      if (!mounted) return;
      setState(() {
        _schedules = ((data['recurring'] as List?) ?? [])
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        _isLoading = false;
      });
      if (announce && posted is int && posted > 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$posted expense${posted == 1 ? '' : 's'} added '
                'from your subscriptions'),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load your subscriptions';
        _isLoading = false;
      });
    }
  }

  Future<void> _setPaused(Map<String, dynamic> schedule, bool paused) async {
    final id = '${schedule['id']}';
    setState(() => _busy.add(id));
    try {
      await ref
          .read(apiClientProvider)
          .put('/db/recurring/$id', data: {'paused': paused});
      await _load(announce: paused == false);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(paused ? 'Could not pause' : 'Could not resume')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  Future<void> _stop(Map<String, dynamic> schedule) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Stop ${schedule['expenseName']}?'),
        content: const Text(
          'It will stop adding new expenses. The ones it already added stay — '
          'that money was really spent.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.errorColor),
            child: const Text('Stop'),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    final id = '${schedule['id']}';
    setState(() => _busy.add(id));
    try {
      await ref.read(apiClientProvider).delete('/db/recurring/$id');
      await _load(announce: false);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not stop it')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Subscriptions')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () async {
          final added = await context.push('/recurring/new');
          if (added == true) _load(announce: false);
        },
        icon: const Icon(Icons.add),
        label: const Text('New'),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _ErrorState(message: _error!, onRetry: _load)
              : _schedules.isEmpty
                  ? const _EmptyState()
                  : RefreshIndicator(
                      onRefresh: () => _load(announce: false),
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: _schedules.length,
                        itemBuilder: (context, index) =>
                            _tile(_schedules[index]),
                      ),
                    ),
    );
  }

  Widget _tile(Map<String, dynamic> schedule) {
    final id = '${schedule['id']}';
    final paused = schedule['paused'] == true;
    final busy = _busy.contains(id);
    final amount = (schedule['amount'] ?? 0).toDouble();

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: (paused ? AppTheme.textSecondary : AppTheme.primaryColor)
              .withValues(alpha: 0.15),
          child: Icon(
            paused ? Icons.pause : Icons.autorenew,
            size: 20,
            color: paused ? AppTheme.textSecondary : AppTheme.primaryColor,
          ),
        ),
        title: Text(
          '${schedule['expenseName']}',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            color: paused ? AppTheme.textSecondary : null,
          ),
        ),
        subtitle: Text(
          paused
              ? 'Paused'
              : '${_frequencyLabel('${schedule['frequency']}')} · next '
                  '${AppDateUtils.formatDateString('${schedule['nextDueDate']}')}',
          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
        ),
        trailing: busy
            ? const SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    AppUtils.formatCurrency(amount,
                        currency: schedule['currency']),
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (choice) {
                      if (choice == 'stop') {
                        _stop(schedule);
                      } else {
                        _setPaused(schedule, choice == 'pause');
                      }
                    },
                    itemBuilder: (context) => [
                      PopupMenuItem(
                        value: paused ? 'resume' : 'pause',
                        child: Text(paused ? 'Resume' : 'Pause'),
                      ),
                      const PopupMenuItem(value: 'stop', child: Text('Stop')),
                    ],
                  ),
                ],
              ),
      ),
    );
  }

  static String _frequencyLabel(String frequency) => switch (frequency) {
        'weekly' => 'Every week',
        'fortnightly' => 'Every two weeks',
        'quarterly' => 'Every three months',
        'yearly' => 'Every year',
        _ => 'Every month',
      };
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.autorenew,
                size: 72, color: AppTheme.primaryColor.withValues(alpha: 0.3)),
            const SizedBox(height: 16),
            const Text('No subscriptions yet',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w600)),
            const SizedBox(height: 8),
            const Text(
              'Add the things you pay for on a schedule — streaming, rent, the '
              'gym — and they record themselves.',
              textAlign: TextAlign.center,
              style: TextStyle(color: AppTheme.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _ErrorState({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.cloud_off, size: 48, color: AppTheme.textSecondary),
          const SizedBox(height: 12),
          Text(message, style: const TextStyle(color: AppTheme.textSecondary)),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    );
  }
}
