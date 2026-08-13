import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/utils/app_theme.dart';
import '../../../core/utils/helpers.dart';

/// Add many expenses at once, from JSON that something else produced.
///
/// The point is not the paste box — it is that the app does not have to be the
/// thing that understands your text. Copy the prompt into whichever chatbot you
/// already use, paste back what it returns, and the same validator that guards
/// our own model's output checks it. When our model is down, or wrong, this is
/// the same door.
///
/// A batch that arrives already parsed (a bank statement read on this device)
/// skips the paste step by passing [initialRows] — the preview and the import
/// below are identical either way.
class BulkImportScreen extends ConsumerStatefulWidget {
  /// Pre-parsed rows, in the same shape the prompt asks a chatbot for.
  final List<Map<String, dynamic>>? initialRows;

  /// Where those rows came from, for the heading.
  final String? sourceLabel;
  final String? eventId;

  const BulkImportScreen({
    super.key,
    this.initialRows,
    this.sourceLabel,
    this.eventId,
  });

  @override
  ConsumerState<BulkImportScreen> createState() => _BulkImportScreenState();
}

class _BulkImportScreenState extends ConsumerState<BulkImportScreen> {
  final _pasteController = TextEditingController();
  String? _prompt;
  Map<String, dynamic>? _preview;
  bool _isBusy = false;
  String? _error;

  bool get _isPreParsed => (widget.initialRows ?? const []).isNotEmpty;

  @override
  void initState() {
    super.initState();
    _loadPrompt();
    if (_isPreParsed) {
      // Straight to the preview: there is nothing to paste.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _check({'expenses': widget.initialRows}),
      );
    }
  }

  @override
  void dispose() {
    _pasteController.dispose();
    super.dispose();
  }

  Future<void> _loadPrompt() async {
    try {
      final response =
          await ref.read(apiClientProvider).get(
                '/db/expense/bulk/prompt',
                queryParameters: widget.eventId == null
                    ? null
                    : {'eventId': widget.eventId},
              );
      if (!mounted) return;
      setState(() => _prompt = '${response.data['prompt'] ?? ''}');
    } catch (_) {
      // The paste box still works without it; only the copy button goes away.
    }
  }

  Future<void> _check(dynamic payload) async {
    setState(() {
      _isBusy = true;
      _error = null;
    });
    try {
      final response = await ref
          .read(apiClientProvider)
          .post('/db/expense/bulk/preview', data: {
        'payload': payload,
        if (widget.eventId != null) 'eventId': widget.eventId,
      });
      if (!mounted) return;
      final preview = Map<String, dynamic>.from(response.data);
      setState(() {
        _preview = preview;
        _error = preview['ok'] == true ? null : '${preview['error'] ?? ''}';
      });
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() => _error = _messageFrom(e) ?? 'Could not read that batch');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _import() async {
    // Send the text, not the preview: the server re-validates either way, and
    // round-tripping its own parse back to it would be the only thing that
    // could disagree with what was shown.
    final payload = _isPreParsed
        ? {'expenses': widget.initialRows}
        : _pasteController.text;

    setState(() {
      _isBusy = true;
      _error = null;
    });
    try {
      final response = await ref
          .read(apiClientProvider)
          .post('/db/expense/bulk', data: {
        'payload': payload,
        if (widget.eventId != null) 'eventId': widget.eventId,
      });
      if (!mounted) return;
      final data = Map<String, dynamic>.from(response.data);
      final imported = data['imported'] ?? 0;
      final failed = data['failed'] ?? 0;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Added $imported expense${imported == 1 ? '' : 's'}'
            '${failed is int && failed > 0 ? ' · $failed skipped' : ''}',
          ),
          backgroundColor: AppTheme.successColor,
        ),
      );
      context.pop(true);
    } on DioException catch (e) {
      if (!mounted) return;
      setState(() => _error = _messageFrom(e) ?? 'Import failed');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  String? _messageFrom(DioException e) {
    final detail = e.response?.data is Map ? e.response!.data['detail'] : null;
    return detail == null ? null : '$detail';
  }

  @override
  Widget build(BuildContext context) {
    final preview = _preview;
    final accepted = (preview?['acceptedCount'] as int?) ?? 0;

    return Scaffold(
      appBar: AppBar(
        title: Text(_isPreParsed
            ? 'Review expenses'
            : widget.eventId == null
                ? 'Bulk add expenses'
                : 'Add event expenses with AI'),
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_isPreParsed)
              _sourceBanner()
            else ...[
              _promptCard(),
              const SizedBox(height: 16),
              _pasteCard(),
            ],
            if (_error != null) ...[
              const SizedBox(height: 16),
              Text(_error!, style: const TextStyle(color: AppTheme.errorColor)),
            ],
            if (preview != null) ...[
              const SizedBox(height: 20),
              _previewList(preview),
            ],
            const SizedBox(height: 24),
            SizedBox(
              height: 50,
              child: ElevatedButton(
                onPressed: (_isBusy || accepted == 0) ? null : _import,
                child: _isBusy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : Text(accepted == 0
                        ? 'Nothing to add yet'
                        : 'Add $accepted expense${accepted == 1 ? '' : 's'}'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _sourceBanner() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.cardColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.lock_outline, size: 18, color: AppTheme.successColor),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              widget.sourceLabel ?? 'Read on this device',
              style: const TextStyle(
                  fontSize: 13, color: AppTheme.textSecondary),
            ),
          ),
        ],
      ),
    );
  }

  Widget _promptCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('1 · Copy this prompt',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text(
            'Paste it into any AI chatbot, then add your expenses underneath '
            'it — a note, a list, whatever you have.',
            style: TextStyle(fontSize: 13, color: AppTheme.textSecondary),
          ),
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: _prompt == null
                  ? null
                  : () async {
                      await Clipboard.setData(ClipboardData(text: _prompt!));
                      if (!mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Prompt copied')),
                      );
                    },
              icon: const Icon(Icons.copy_all_outlined, size: 18),
              label: Text(_prompt == null ? 'Loading prompt…' : 'Copy prompt'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pasteCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.cardColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('2 · Paste what it gave back',
              style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          TextField(
            controller: _pasteController,
            maxLines: 8,
            style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            decoration: const InputDecoration(
              hintText: '{ "expenses": [ … ] }',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              TextButton.icon(
                onPressed: () async {
                  final data = await Clipboard.getData('text/plain');
                  if (data?.text != null) {
                    _pasteController.text = data!.text!;
                  }
                },
                icon: const Icon(Icons.paste, size: 18),
                label: const Text('Paste'),
              ),
              const Spacer(),
              FilledButton.tonal(
                onPressed: _isBusy || _pasteController.text.trim().isEmpty
                    ? null
                    : () => _check(_pasteController.text),
                child: const Text('Check'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _previewList(Map<String, dynamic> preview) {
    final rows = (preview['rows'] as List?) ?? const [];
    final accepted = preview['acceptedCount'] ?? 0;
    final rejected = preview['rejectedCount'] ?? 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          rejected == 0
              ? '$accepted ready to add'
              : '$accepted ready · $rejected skipped',
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 4),
        const Text(
          'Nothing is saved until you confirm.',
          style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
        ),
        const SizedBox(height: 12),
        for (final row in rows) _previewRow(row),
      ],
    );
  }

  Widget _previewRow(dynamic row) {
    final ok = row['ok'] == true;
    final expense = row['expense'];
    final warnings = (row['warnings'] as List?) ?? const [];
    final errors = (row['errors'] as List?) ?? const [];

    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(
          ok ? Icons.check_circle_outline : Icons.remove_circle_outline,
          color: ok ? AppTheme.successColor : AppTheme.errorColor,
          size: 20,
        ),
        title: Text(
          ok ? '${expense['expenseName']}' : '${row['name'] ?? 'Unnamed row'}',
          style: TextStyle(
            fontWeight: FontWeight.w600,
            // A skipped row is context, not a thing to read closely.
            color: ok ? null : AppTheme.textSecondary,
          ),
        ),
        subtitle: Text(
          ok
              ? '${expense['date']} · ${expense['category']}'
                  '${warnings.isEmpty ? '' : '\n${warnings.join('\n')}'}'
              : errors.join(', '),
          style: TextStyle(
            fontSize: 12,
            color: ok && warnings.isEmpty
                ? AppTheme.textSecondary
                : (ok ? Colors.orange : AppTheme.errorColor),
          ),
        ),
        isThreeLine: ok && warnings.isNotEmpty,
        trailing: ok
            ? Text(
                AppUtils.formatCurrency(
                  ((expense['amount'] as num?) ?? 0).toDouble(),
                ),
                style: const TextStyle(fontWeight: FontWeight.bold),
              )
            : null,
      ),
    );
  }
}
