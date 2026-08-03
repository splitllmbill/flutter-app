import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/utils/app_theme.dart';
import '../../../core/utils/date_utils.dart';
import '../../../core/utils/error_messages.dart';
import '../../../core/utils/helpers.dart';

/// Everything that touched the user's shared money, and a way to reverse it.
///
/// The feed exists because an edit someone else made to a shared balance is
/// otherwise indistinguishable from a mistake — you see the number move, not
/// who moved it.
class ActivityScreen extends ConsumerStatefulWidget {
  const ActivityScreen({super.key});

  @override
  ConsumerState<ActivityScreen> createState() => _ActivityScreenState();
}

class _ActivityScreenState extends ConsumerState<ActivityScreen> {
  List<Map<String, dynamic>> _entries = [];
  bool _isLoading = true;
  String? _busyId;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _isLoading = true);
    try {
      final res = await ref.read(apiClientProvider).get('/db/activity');
      if (!mounted) return;
      setState(() {
        _entries = asMapList(res.data);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _isLoading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content:
                Text(friendlyError(e, fallback: 'Could not load activity.'))),
      );
    }
  }

  Future<void> _undo(Map<String, dynamic> entry) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Undo this?'),
        content: Text(
          '${entry['actorName']} ${entry['actionLabel']} ${entry['summary']}.\n\n'
          'Undoing puts it back the way it was. Everyone involved will see it '
          'in their activity too.',
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel')),
          ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Undo')),
        ],
      ),
    );
    if (confirm != true) return;

    setState(() => _busyId = entry['id'] as String?);
    try {
      await ref
          .read(apiClientProvider)
          .post('/db/activity/${entry['id']}/undo');
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Undone'), backgroundColor: AppTheme.successColor),
      );
      await _load();
    } catch (e) {
      if (!mounted) return;
      // The backend refuses a stale undo with a specific reason (someone
      // edited it since, it was already undone) — surface that, not "failed".
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(friendlyError(e, fallback: 'Could not undo that.'))),
      );
    } finally {
      if (mounted) setState(() => _busyId = null);
    }
  }

  IconData _iconFor(String action) {
    switch (action) {
      case 'create':
        return Icons.add_circle_outline;
      case 'update':
        return Icons.edit_outlined;
      case 'delete':
        return Icons.delete_outline;
      case 'settle':
        return Icons.handshake_outlined;
      case 'undo':
        return Icons.undo;
      default:
        return Icons.history;
    }
  }

  Color _colorFor(String action) {
    switch (action) {
      case 'delete':
        return AppTheme.errorColor;
      case 'settle':
        return AppTheme.successColor;
      default:
        return AppTheme.primaryColor;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Activity'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _load,
              child: _entries.isEmpty
                  ? ListView(
                      children: const [
                        SizedBox(height: 120),
                        Center(
                          child: Padding(
                            padding: EdgeInsets.all(32),
                            child: Text(
                              'Nothing yet. Changes to your expenses, groups, '
                              'and settle-ups show up here.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppTheme.textSecondary),
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: _entries.length,
                      itemBuilder: (context, index) {
                        final entry = _entries[index];
                        final action = entry['action']?.toString() ?? '';
                        final undone = entry['undone'] == true;
                        final canUndo = entry['canUndo'] == true && !undone;
                        final busy = _busyId == entry['id'];

                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: CircleAvatar(
                              backgroundColor: _colorFor(action)
                                  .withValues(alpha: 0.15),
                              child: Icon(_iconFor(action),
                                  color: _colorFor(action), size: 20),
                            ),
                            title: Text(
                              '${entry['actorName']} ${entry['actionLabel']} '
                              '${entry['summary']}',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                decoration: undone
                                    ? TextDecoration.lineThrough
                                    : null,
                                color: undone
                                    ? AppTheme.textSecondary
                                    : null,
                              ),
                            ),
                            subtitle: Text(
                              undone
                                  ? '${AppDateUtils.formatDateString(entry['createdAt'] ?? '')} • undone'
                                  : AppDateUtils.formatDateString(
                                      entry['createdAt'] ?? ''),
                              style: const TextStyle(
                                  color: AppTheme.textSecondary, fontSize: 12),
                            ),
                            trailing: canUndo
                                ? (busy
                                    ? const SizedBox(
                                        width: 20,
                                        height: 20,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : TextButton.icon(
                                        onPressed: () => _undo(entry),
                                        icon: const Icon(Icons.undo, size: 16),
                                        label: const Text('Undo'),
                                      ))
                                : null,
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
