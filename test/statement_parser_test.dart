import 'package:flutter_test/flutter_test.dart';
import 'package:splitllm/core/services/statement_parser.dart';

/// The parser is the half of statement import that can be proven correct, so
/// it is tested against the shapes banks actually print. The PDF decoding
/// around it cannot be tested here, which is exactly why this part is pure
/// Dart and lives on its own.
void main() {
  group('StatementParser', () {
    test('reads a typical debit row, ignoring the running balance', () {
      final result = StatementParser.parse(
        '03/08/2026  UPI/DR/402213/SWIGGY  1,240.50  15,000.00',
      );
      expect(result.rows, hasLength(1));
      final row = result.rows.single;
      expect(row.date, '2026-08-03');
      expect(row.amount, 1240.50); // not the 15,000 balance
      expect(row.description.toUpperCase(), contains('SWIGGY'));
    });

    test('a single amount on the line is the transaction', () {
      final result = StatementParser.parse('05-08-2026  ATM WITHDRAWAL  2000');
      expect(result.rows.single.amount, 2000);
    });

    test('handles the date formats banks actually print', () {
      for (final line in [
        '03/08/2026 Coffee 100',
        '03-08-2026 Coffee 100',
        '03 Aug 2026 Coffee 100',
        '03-Aug-2026 Coffee 100',
      ]) {
        final result = StatementParser.parse(line);
        expect(result.rows.single.date, '2026-08-03', reason: line);
      }
    });

    test('anchors two-digit years to this century, not 1926', () {
      final result = StatementParser.parse('03/08/26 Coffee 100', assumeYear: 2026);
      expect(result.rows.single.date, '2026-08-03');
    });

    test('money coming in is not an expense', () {
      final result = StatementParser.parse('''
03/08/2026  SALARY AUG  85,000.00  Cr  90,000.00
04/08/2026  NEFT REFUND AMAZON  1,200.00  Cr  91,200.00
05/08/2026  UPI/DR/BLINKIT  450.00  90,750.00
''');
      expect(result.rows, hasLength(1));
      expect(result.rows.single.amount, 450.00);
      expect(result.creditsSkipped, 2);
    });

    test('skips the scaffolding around the transactions', () {
      final result = StatementParser.parse('''
Statement of Account
Account Number: 1234567890
01/08/2026  Opening Balance  10,000.00
03/08/2026  UPI/DR/ZOMATO  500.00  9,500.00
31/08/2026  Closing Balance  9,500.00
Page 1 of 3
''');
      expect(result.rows, hasLength(1));
      expect(result.rows.single.description.toUpperCase(), contains('ZOMATO'));
    });

    test('lines with no date at all are not transactions', () {
      final result = StatementParser.parse('''
Dear Customer, your statement is enclosed.
Thank you for banking with us.
''');
      expect(result.rows, isEmpty);
    });

    test('a dated line with no amount is counted, not silently dropped', () {
      final result = StatementParser.parse('03/08/2026  CHEQUE DEPOSITED');
      expect(result.rows, isEmpty);
      expect(result.unparsedLines, 1);
    });

    test('picks the merchant out of a reference-heavy description', () {
      final result = StatementParser.parse(
        '03/08/2026  UPI/402213456789/BIGBASKET/HDFC0001  899.00  8,601.00',
      );
      expect(result.rows.single.description.toUpperCase(), contains('BIGBASKET'));
    });

    test('rejects impossible dates rather than inventing one', () {
      final result = StatementParser.parse('45/13/2026  Something  100');
      expect(result.rows, isEmpty);
    });

    test('converts to the shared bulk-import shape', () {
      final row = StatementParser.parse('03/08/2026 Chai 40').rows.single;
      final bulk = row.toBulkRow();
      expect(bulk['name'], isNotEmpty);
      expect(bulk['amount'], 40);
      expect(bulk['date'], '2026-08-03');
    });

    test('an amount without thousands separators is still an amount', () {
      // The first cut of this only matched numbers in 1,234.56 form, so a
      // statement that prints 12500.75 read as a line with no amount at all.
      final result = StatementParser.parse('03/08/2026  RENT  12500.75  40000.00');
      expect(result.rows.single.amount, 12500.75);
    });

    test('a reference number is not an amount', () {
      final result = StatementParser.parse(
        '03/08/2026  NEFT/000123456789/ACME CORP  750.00  9,250.00',
      );
      expect(result.rows.single.amount, 750.00);
      expect(result.rows.single.description.toUpperCase(), contains('ACME'));
    });

    test('reads the decorations banks put on amounts', () {
      const lines = {
        '03/08/2026  CAR DOWNPAYMENT  2,00,000.00  50,000.00': 200000.00,
        '03/08/2026  ELECTRICITY BILL  1,450.00Dr  8,000.00': 1450.00,
        '03/08/2026  CAFE  \u20B9250.00  7,750.00': 250.00,
      };
      lines.forEach((line, expected) {
        expect(StatementParser.parse(line).rows.single.amount, expected,
            reason: line);
      });
    });

    test('a zero-amount line is not an expense', () {
      final result = StatementParser.parse('03/08/2026  FAILED TXN  0.00');
      expect(result.rows, isEmpty);
      expect(result.unparsedLines, 1);
    });

    test('a whole statement parses end to end', () {
      final result = StatementParser.parse('''
HDFC BANK - Statement of Account
Account Number: 50100123456789

Date        Narration                          Withdrawal    Deposit     Balance
01/08/2026  Opening Balance                                              20,000.00
02/08/2026  UPI/DR/9988/SWIGGY/HDFC            1,240.50                  18,759.50
03/08/2026  SALARY CREDIT AUGUST                             85,000.00  103,759.50
04/08/2026  UPI/DR/1122/BIGBASKET/ICIC           899.00                  102,860.50
05/08/2026  ATM CASH WITHDRAWAL                2,000.00                  100,860.50
31/08/2026  Closing Balance                                              100,860.50
''');
      expect(result.rows, hasLength(3));
      expect(result.rows.map((r) => r.amount), [1240.50, 899.00, 2000.00]);
      expect(result.creditsSkipped, 1);
    });
  });
}
