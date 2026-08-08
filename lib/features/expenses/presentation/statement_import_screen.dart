import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/services/statement_parser.dart';
import '../../../core/services/statement_pdf_reader.dart';
import '../../../core/utils/app_theme.dart';
import 'bulk_import_screen.dart';

/// Turn a bank statement PDF into personal expenses.
///
/// The statement is opened, decrypted and read **on this device**. The file and
/// its password are never uploaded — the only thing that reaches the server is
/// the list of expenses, after the user has seen it and pressed import. That is
/// the whole reason this screen exists instead of a file upload endpoint.
class StatementImportScreen extends StatefulWidget {
  const StatementImportScreen({super.key});

  @override
  State<StatementImportScreen> createState() => _StatementImportScreenState();
}

class _StatementImportScreenState extends State<StatementImportScreen> {
  final _passwordController = TextEditingController();

  String? _fileName;
  Uint8List? _bytes;
  bool _needsPassword = false;
  bool _isBusy = false;
  String? _error;
  StatementParseResult? _result;

  @override
  void dispose() {
    // The statement lives in memory only as long as this screen does.
    _passwordController.dispose();
    _bytes = null;
    super.dispose();
  }

  Future<void> _pickFile() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;
    final file = picked.files.first;
    if (file.bytes == null) {
      setState(() => _error = 'Could not read that file');
      return;
    }

    setState(() {
      _fileName = file.name;
      _bytes = file.bytes;
      _needsPassword = false;
      _error = null;
      _result = null;
      _passwordController.clear();
    });
    await _read();
  }

  Future<void> _read() async {
    final bytes = _bytes;
    if (bytes == null) return;

    setState(() {
      _isBusy = true;
      _error = null;
    });

    try {
      final password = _passwordController.text.trim();
      final text = await StatementPdfReader.extractText(
        bytes,
        password: password.isEmpty ? null : password,
      );
      final result = StatementParser.parse(text);
      if (!mounted) return;
      setState(() {
        _result = result;
        _needsPassword = false;
        _error = result.isEmpty
            ? 'No expenses found in this statement. It may use a layout this '
                'reader does not recognise — the copy-a-prompt route can '
                'usually still handle it.'
            : null;
      });
    } on StatementPdfException catch (e) {
      if (!mounted) return;
      setState(() {
        _needsPassword = e.code != StatementPdfReader.noText;
        _error = switch (e.code) {
          StatementPdfReader.passwordRequired =>
            'This statement is password protected.',
          StatementPdfReader.wrongPassword =>
            'That password did not open the file.',
          _ => 'This PDF has no text in it — it looks like a scan or a photo, '
              'so there is nothing to read.',
        };
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _error = 'Could not read that PDF');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _review() async {
    final result = _result;
    if (result == null || result.isEmpty) return;

    final added = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => BulkImportScreen(
          initialRows: result.rows.map((r) => r.toBulkRow()).toList(),
          sourceLabel: _fileName ?? 'Bank statement',
        ),
      ),
    );
    if (added == true && mounted) context.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;

    return Scaffold(
      appBar: AppBar(title: const Text('Import bank statement')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const _PrivacyNote(),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _isBusy ? null : _pickFile,
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(_fileName == null ? 'Choose a PDF' : 'Choose another PDF'),
          ),
          if (_fileName != null) ...[
            const SizedBox(height: 8),
            Text(
              _fileName!,
              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
            ),
          ],
          if (_needsPassword) ...[
            const SizedBox(height: 16),
            TextField(
              controller: _passwordController,
              obscureText: true,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'Statement password',
                helperText: 'Used here and then forgotten. It is never sent '
                    'anywhere.',
                helperMaxLines: 2,
                border: OutlineInputBorder(),
              ),
              onSubmitted: (_) => _read(),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _isBusy ? null : _read,
              child: const Text('Unlock and read'),
            ),
          ],
          if (_isBusy) ...[
            const SizedBox(height: 24),
            const Center(child: CircularProgressIndicator()),
            const SizedBox(height: 8),
            const Center(
              child: Text(
                'Reading on this device…',
                style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
              ),
            ),
          ],
          if (_error != null) ...[
            const SizedBox(height: 16),
            _Notice(
              icon: Icons.info_outline,
              color: AppTheme.warningColor,
              text: _error!,
            ),
          ],
          if (result != null && !result.isEmpty) ...[
            const SizedBox(height: 20),
            _Summary(result: result),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _isBusy ? null : _review,
              icon: const Icon(Icons.fact_check_outlined),
              label: Text('Review ${result.rows.length} expense'
                  '${result.rows.length == 1 ? '' : 's'}'),
            ),
            const SizedBox(height: 8),
            const Text(
              'Nothing is saved until you confirm on the next screen.',
              style: TextStyle(color: AppTheme.textSecondary, fontSize: 12),
            ),
          ],
        ],
      ),
    );
  }
}

class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote();

  @override
  Widget build(BuildContext context) {
    return _Notice(
      icon: Icons.lock_outline,
      color: AppTheme.successColor,
      text: 'Your statement is opened and read on this phone. The file and its '
          'password never leave it — only the expenses you confirm are saved.',
    );
  }
}

class _Notice extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;

  const _Notice({required this.icon, required this.color, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: const TextStyle(fontSize: 13)),
          ),
        ],
      ),
    );
  }
}

/// What the parser did — including what it left out, so "it missed things" is
/// answerable without opening the PDF again.
class _Summary extends StatelessWidget {
  final StatementParseResult result;

  const _Summary({required this.result});

  @override
  Widget build(BuildContext context) {
    final lines = <String>[
      '${result.rows.length} expense${result.rows.length == 1 ? '' : 's'} found',
      if (result.creditsSkipped > 0)
        '${result.creditsSkipped} money-in row'
            '${result.creditsSkipped == 1 ? '' : 's'} skipped',
      if (result.unparsedLines > 0)
        '${result.unparsedLines} line${result.unparsedLines == 1 ? '' : 's'} '
            'could not be read',
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final line in lines)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(line),
              ),
          ],
        ),
      ),
    );
  }
}
