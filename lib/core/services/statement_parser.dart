/// Turns the text of a bank statement into candidate expenses.
///
/// Pure Dart on purpose: no Flutter, no I/O, no network. That keeps it unit
/// testable, and it is the half of statement import that can actually be
/// proven correct — the PDF decoding around it cannot.
///
/// **Nothing here leaves the device.** The caller extracts text from the PDF
/// locally, runs it through this, and sends only the resulting expenses. The
/// statement bytes and the password never go near the server.
///
/// Bank layouts vary enormously, so this is deliberately a *proposal*: it
/// errs towards picking up too much and showing it, rather than silently
/// deciding for you. Whatever it produces goes to the same preview screen as
/// everything else, where rows can be seen before anything is saved.
library;

/// One row the parser believes is money going out.
class StatementRow {
  final String date; // YYYY-MM-DD
  final String description;
  final double amount;

  const StatementRow({
    required this.date,
    required this.description,
    required this.amount,
  });

  /// The shared bulk-import shape, so this feeds the same validator and
  /// preview as a chatbot's JSON.
  Map<String, dynamic> toBulkRow() => {
        'name': description,
        'amount': amount,
        'date': date,
      };
}

class StatementParseResult {
  final List<StatementRow> rows;

  /// Lines that looked like transactions but were read as money coming in.
  /// Reported so "it missed half my statement" is answerable.
  final int creditsSkipped;

  /// Lines with a date that yielded no usable amount.
  final int unparsedLines;

  const StatementParseResult({
    required this.rows,
    this.creditsSkipped = 0,
    this.unparsedLines = 0,
  });

  bool get isEmpty => rows.isEmpty;
}

class StatementParser {
  /// Dates at the start of a line, in the orders banks actually print.
  static final _leadingDate = RegExp(
    r'^\s*(\d{1,2})[-/\s]([A-Za-z]{3,9}|\d{1,2})[-/\s](\d{2,4})\b',
  );

  /// Whitespace-delimited chunks of a line.
  static final _token = RegExp(r'\S+');

  /// A token that is a number and nothing else — optional currency symbol,
  /// sign, brackets, thousands separators, two decimals, a trailing Cr/Dr.
  ///
  /// Matching whole tokens rather than digits wherever they appear is what
  /// keeps the 402213 in `UPI/DR/402213/SWIGGY` from being read as ₹402,213.
  static final _moneyToken = RegExp(
    r'^[(\[]?[\u20B9\u0024\u20AC\u00A3\u00A5]?[-+]?'
    r'(?:\d{1,3}(?:,\d{2,3})+|\d+)(?:\.\d{1,2})?'
    r'[)\]]?(?:cr|dr)?[-+]?$',
    caseSensitive: false,
  );

  static const _months = {
    'jan': 1, 'feb': 2, 'mar': 3, 'apr': 4, 'may': 5, 'jun': 6,
    'jul': 7, 'aug': 8, 'sep': 9, 'oct': 10, 'nov': 11, 'dec': 12,
  };

  /// Words that mark a line as money *in*, not an expense.
  static const _creditMarkers = [
    ' cr', 'credit', 'deposit', 'salary', 'refund', 'reversal', 'cashback',
    'interest paid', 'received',
  ];

  /// Lines that are structure rather than transactions.
  static const _noiseMarkers = [
    'opening balance', 'closing balance', 'balance b/f', 'balance c/f',
    'brought forward', 'carried forward', 'total', 'statement of account',
    'page ', 'account number', 'ifsc', 'branch', 'summary',
  ];

  /// Parse statement text into candidate expenses.
  ///
  /// [assumeYear] fills in two-digit or missing years; defaults to now.
  static StatementParseResult parse(String text, {int? assumeYear}) {
    final rows = <StatementRow>[];
    var credits = 0;
    var unparsed = 0;

    for (final rawLine in text.split('\n')) {
      final line = rawLine.replaceAll('\t', ' ').trim();
      if (line.isEmpty) continue;

      final lower = line.toLowerCase();
      if (_noiseMarkers.any(lower.contains)) continue;

      final dateMatch = _leadingDate.firstMatch(line);
      if (dateMatch == null) continue;

      final date = _toIsoDate(dateMatch, assumeYear: assumeYear);
      if (date == null) continue;

      final rest = line.substring(dateMatch.end);
      final moneyTokens = _token
          .allMatches(rest)
          .where((m) => _moneyToken.hasMatch(m.group(0)!))
          .toList();
      final amounts = moneyTokens
          .map((m) => _amountOf(m.group(0)!))
          .whereType<double>()
          .where((v) => v > 0)
          .toList();

      if (amounts.isEmpty) {
        unparsed++;
        continue;
      }

      if (_creditMarkers.any(lower.contains)) {
        credits++;
        continue;
      }

      // Most layouts end a row with the running balance, so with two or more
      // numbers the last one is almost always that, not the transaction.
      final amount = amounts.length == 1
          ? amounts.first
          : amounts[amounts.length - 2];

      final description = _describe(rest, upto: moneyTokens.first.start);
      if (description.isEmpty) {
        unparsed++;
        continue;
      }

      rows.add(StatementRow(
        date: date,
        description: description,
        amount: amount,
      ));
    }

    return StatementParseResult(
      rows: rows,
      creditsSkipped: credits,
      unparsedLines: unparsed,
    );
  }

  /// The value of a money token, once the decoration is off it.
  static double? _amountOf(String token) =>
      double.tryParse(token.replaceAll(RegExp(r'[^0-9.]'), ''));

  /// The human-readable part of a row: everything before the first amount,
  /// tidied.
  static String _describe(String rest, {required int upto}) {
    var description = rest.substring(0, upto)
        .replaceAll(RegExp(r'\s+'), ' ')
        .replaceAll(RegExp(r'^[\s\-|:]+|[\s\-|:]+$'), '')
        .trim();

    // Bank reference numbers dominate the text and mean nothing to a person;
    // keep the recognisable part.
    final parts = description
        .split(RegExp(r'[/|]'))
        .map((p) => p.trim())
        .where((p) => p.length > 2 && !RegExp(r'^\d+$').hasMatch(p))
        .toList();
    if (parts.length > 1) {
      // The longest fragment with letters is usually the merchant.
      parts.sort((a, b) => b.length.compareTo(a.length));
      final named = parts.firstWhere(
        (p) => RegExp(r'[A-Za-z]{3}').hasMatch(p),
        orElse: () => parts.first,
      );
      description = named;
    }

    if (description.length > 80) description = description.substring(0, 80).trim();
    return description;
  }

  static String? _toIsoDate(RegExpMatch match, {int? assumeYear}) {
    final day = int.tryParse(match.group(1)!);
    final monthRaw = match.group(2)!.toLowerCase();
    final yearRaw = match.group(3)!;

    final month = int.tryParse(monthRaw) ??
        _months[monthRaw.substring(0, monthRaw.length < 3 ? monthRaw.length : 3)];
    if (day == null || month == null) return null;
    if (day < 1 || day > 31 || month < 1 || month > 12) return null;

    var year = int.tryParse(yearRaw);
    if (year == null) return null;
    if (yearRaw.length <= 2) {
      // A statement is not from the 1900s; anchor two-digit years to this one.
      final century = (assumeYear ?? DateTime.now().year) ~/ 100 * 100;
      year += century;
    }
    if (year < 1990 || year > 2100) return null;

    final d = day.toString().padLeft(2, '0');
    final m = month.toString().padLeft(2, '0');
    return '$year-$m-$d';
  }
}
