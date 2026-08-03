import 'package:flutter/material.dart';

import '../constants/currencies.dart';
import '../services/api_client.dart';
import '../utils/app_theme.dart';
import '../utils/helpers.dart';

/// Editor for a `{currency code: rate}` table.
///
/// Each row reads `1 <code> = <rate> <base>`. There is no rate feed behind
/// this: the number a person is actually charged includes their card's forex
/// markup, so the person entering the expense is the only one who knows it.
/// That makes this a plain data-entry surface, not a display of something we
/// fetched.
class FxRatesEditor extends StatelessWidget {
  /// Currency the rates are quoted *into* — the group's, or the user's default.
  final String baseCurrency;

  /// Current table. Keys are ISO codes, values are rates into [baseCurrency].
  final Map<String, double> rates;

  final ValueChanged<Map<String, double>> onChanged;

  /// Shown above the rows to explain what the table is for in this context.
  final String helperText;

  const FxRatesEditor({
    super.key,
    required this.baseCurrency,
    required this.rates,
    required this.onChanged,
    required this.helperText,
  });

  Future<void> _addOrEdit(BuildContext context, {String? existingCode}) async {
    var code = existingCode ??
        Currencies.all.firstWhere((c) => c.code != baseCurrency).code;
    final rateController = TextEditingController(
      text: existingCode != null ? (rates[existingCode]?.toString() ?? '') : '',
    );

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(existingCode == null ? 'Add a rate' : 'Edit rate'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (existingCode == null)
                DropdownButtonFormField<String>(
                  value: code,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Currency'),
                  dropdownColor: AppTheme.cardColor,
                  items: Currencies.all
                      // A currency's rate against itself is always 1.
                      .where((c) => c.code != baseCurrency)
                      .map((c) => DropdownMenuItem(
                            value: c.code,
                            child: Text('${c.symbol}  ${c.code} — ${c.name}'),
                          ))
                      .toList(),
                  onChanged: (v) => setDialogState(() => code = v ?? code),
                )
              else
                Text('1 $code equals',
                    style: const TextStyle(color: AppTheme.textSecondary)),
              const SizedBox(height: 12),
              TextField(
                controller: rateController,
                autofocus: existingCode != null,
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'How many $baseCurrency is 1 $code?',
                  prefixText: '${Currencies.symbolFor(baseCurrency)} ',
                  helperText: 'Use the rate you were actually charged, '
                      'including any forex markup.',
                  helperMaxLines: 3,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved != true) return;
    final value = double.tryParse(rateController.text.trim());
    if (value == null || value <= 0) return;
    onChanged({...rates, code: value});
  }

  @override
  Widget build(BuildContext context) {
    final entries = rates.entries.toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(
              child: Text('Exchange rates',
                  style:
                      TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
            ),
            TextButton.icon(
              onPressed: () => _addOrEdit(context),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add'),
            ),
          ],
        ),
        Text(
          helperText,
          style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
        ),
        const SizedBox(height: 8),
        if (entries.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              'No rates set. Amounts in other currencies will be counted as '
              '$baseCurrency until you add one.',
              style: const TextStyle(
                  color: AppTheme.textSecondary, fontSize: 12),
            ),
          )
        else
          ...entries.map((entry) {
            final currency = Currencies.byCode(entry.key);
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                dense: true,
                onTap: () => _addOrEdit(context, existingCode: entry.key),
                leading: CircleAvatar(
                  backgroundColor:
                      AppTheme.primaryColor.withValues(alpha: 0.15),
                  child: Text(
                    currency.symbol,
                    style: const TextStyle(
                        color: AppTheme.primaryColor,
                        fontWeight: FontWeight.bold),
                  ),
                ),
                title: Text('1 ${entry.key} = '
                    '${Currencies.symbolFor(baseCurrency)}${entry.value}'),
                subtitle: Text(currency.name,
                    style: const TextStyle(fontSize: 12)),
                trailing: IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  tooltip: 'Remove',
                  onPressed: () {
                    final next = Map<String, double>.from(rates)
                      ..remove(entry.key);
                    onChanged(next);
                  },
                ),
              ),
            );
          }),
      ],
    );
  }
}

/// Parse a `fxRates` map off an API response into a typed table.
Map<String, double> parseFxRates(dynamic raw) {
  if (raw is! Map) return {};
  final out = <String, double>{};
  raw.forEach((key, value) {
    final rate = value is num ? value.toDouble() : double.tryParse('$value');
    if (rate != null && rate > 0) out['$key'.toUpperCase()] = rate;
  });
  return out;
}

/// What `GET /db/fx/rate` had to say about a pair.
///
/// [known] is the part that matters: the backend answers with 1.0 when it has
/// no rate, which is indistinguishable from a genuine parity rate. Its
/// `source` field is what separates the two, so the caller can ask the user
/// for a number instead of converting behind their back.
class FxRateLookup {
  final double rate;
  final bool known;

  const FxRateLookup({required this.rate, required this.known});
}

/// Fetch the rate the backend would apply for [from] → [to].
///
/// [eventId] scopes the lookup to a group's own table, matching how the write
/// path resolves it — so what this previews is what gets recorded.
Future<FxRateLookup> fetchFxRate(
  ApiClient api, {
  required String from,
  required String to,
  String? eventId,
}) async {
  try {
    final res = await api.get('/db/fx/rate', queryParameters: {
      'from_currency': from,
      'to_currency': to,
      if (eventId != null) 'event_id': eventId,
    });
    final data = Map<String, dynamic>.from(res.data);
    return FxRateLookup(
      rate: (data['rate'] ?? 1).toDouble(),
      known: data['source'] != 'none',
    );
  } catch (_) {
    // Treat an unreachable lookup as "unknown" rather than parity: prompting
    // for a rate is recoverable, silently recording the wrong one is not.
    return const FxRateLookup(rate: 1, known: false);
  }
}

/// The per-expense rate input, shown when an expense's currency differs from
/// the currency it will be stored in.
///
/// Prefilled from the group's or the user's saved table when there is one, and
/// visibly flagged when there isn't — an unknown pair converting at 1.0 is the
/// failure this field exists to prevent.
class FxRateField extends StatelessWidget {
  final TextEditingController controller;

  /// Currency the amount was entered in.
  final String currency;

  /// Currency the amount will be stored in.
  final String baseCurrency;

  /// False when no saved rate covered this pair.
  final bool hasKnownRate;

  /// Amount in [currency], used to preview what will be recorded. Null hides
  /// the preview.
  final double? amount;

  final VoidCallback? onChanged;

  const FxRateField({
    super.key,
    required this.controller,
    required this.currency,
    required this.baseCurrency,
    required this.hasKnownRate,
    this.amount,
    this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final rate = double.tryParse(controller.text.trim());
    final converted = (amount != null && rate != null) ? amount! * rate : null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          controller: controller,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Exchange rate — 1 $currency in $baseCurrency',
            prefixIcon: const Icon(Icons.swap_horiz),
            prefixText: '${Currencies.symbolFor(baseCurrency)} ',
            helperMaxLines: 3,
            helperText: hasKnownRate
                ? 'From your saved rates. Change it if this cost you '
                    'something different.'
                : 'No saved rate for $currency → $baseCurrency. Enter what it '
                    'actually cost you, markup included.',
            helperStyle:
                TextStyle(color: hasKnownRate ? null : AppTheme.errorColor),
          ),
          onChanged: (_) => onChanged?.call(),
          validator: (v) {
            final entered = double.tryParse((v ?? '').trim());
            if (entered == null || entered <= 0) {
              return 'Enter the rate you were charged';
            }
            return null;
          },
        ),
        if (converted != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Recorded as '
              '${AppUtils.formatCurrency(converted, currency: baseCurrency)} '
              '$baseCurrency',
              style:
                  const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
            ),
          ),
      ],
    );
  }
}
