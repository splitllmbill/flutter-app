import '../utils/helpers.dart';

/// Amounts held in more than one currency at once.
///
/// Group balances are tracked per currency by the backend — "you owe $40 and
/// are owed ₹600" is the exact truth, and collapsing it into one number needs
/// a conversion rate that every member may see differently. This keeps the raw
/// bag around so the UI can show either form.
class MoneyBag {
  final Map<String, double> byCurrency;

  const MoneyBag(this.byCurrency);

  const MoneyBag.empty() : byCurrency = const {};

  factory MoneyBag.fromJson(dynamic json) {
    final amounts = <String, double>{};
    if (json is Map) {
      json.forEach((code, value) {
        final amount =
            value is num ? value.toDouble() : double.tryParse('$value') ?? 0.0;
        if (amount != 0) amounts['$code'.toUpperCase()] = amount;
      });
    }
    return MoneyBag(amounts);
  }

  /// Conversion rates keyed by currency code, as sent alongside balances.
  static Map<String, double> ratesFromJson(dynamic json) {
    final rates = <String, double>{};
    if (json is Map) {
      json.forEach((code, value) {
        final rate =
            value is num ? value.toDouble() : double.tryParse('$value') ?? 1.0;
        rates['$code'.toUpperCase()] = rate;
      });
    }
    return rates;
  }

  bool get isEmpty => byCurrency.isEmpty;

  bool get isNotEmpty => byCurrency.isNotEmpty;

  /// Currency codes, in a stable order so the UI does not reshuffle on rebuild.
  List<String> get codes => byCurrency.keys.toList()..sort();

  bool get isSingleCurrency => byCurrency.length == 1;

  /// The amounts pointing one way (owed), as positive numbers.
  MoneyBag get owing => MoneyBag({
        for (final entry in byCurrency.entries)
          if (entry.value > 0) entry.key: entry.value,
      });

  /// The amounts pointing the other way, as positive numbers.
  MoneyBag get owed => MoneyBag({
        for (final entry in byCurrency.entries)
          if (entry.value < 0) entry.key: -entry.value,
      });

  MoneyBag get absolute => MoneyBag({
        for (final entry in byCurrency.entries) entry.key: entry.value.abs(),
      });

  MoneyBag plus(MoneyBag other) {
    final merged = Map<String, double>.from(byCurrency);
    other.byCurrency.forEach((code, amount) {
      merged[code] = (merged[code] ?? 0) + amount;
    });
    merged.removeWhere((_, amount) => amount == 0);
    return MoneyBag(merged);
  }

  /// Collapse into a single number using [rates] (missing rates count as 1:1).
  double convert(Map<String, double> rates) {
    var total = 0.0;
    byCurrency.forEach((code, amount) => total += amount * (rates[code] ?? 1.0));
    return total;
  }

  /// "$50 + ₹300" — every currency spelled out, nothing converted.
  String format() => codes
      .map((code) => AppUtils.formatCurrency(byCurrency[code]!, currency: code))
      .join(' + ');
}
