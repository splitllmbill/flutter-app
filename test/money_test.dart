import 'package:flutter_test/flutter_test.dart';
import 'package:splitllm/core/models/money.dart';

void main() {
  group('MoneyBag', () {
    test('parses per-currency amounts and drops zeroes', () {
      final bag = MoneyBag.fromJson({'usd': -50, 'INR': 300.0, 'EUR': 0});
      expect(bag.byCurrency, {'USD': -50.0, 'INR': 300.0});
      expect(bag.codes, ['INR', 'USD']);
      expect(bag.isSingleCurrency, isFalse);
    });

    test('splits the two directions a mixed balance points in', () {
      // Owed $50, owing ₹300 at the same time.
      final bag = MoneyBag.fromJson({'USD': -50, 'INR': 300});
      expect(bag.owed.byCurrency, {'USD': 50.0});
      expect(bag.owing.byCurrency, {'INR': 300.0});
    });

    test('converts with the viewer rates, netting across currencies', () {
      final bag = MoneyBag.fromJson({'USD': -50, 'INR': 300});
      expect(bag.convert({'USD': 80.0, 'INR': 1.0}), -3700.0);
      // A member whose card charged more per dollar is owed more.
      expect(bag.convert({'USD': 100.0, 'INR': 1.0}), -4700.0);
    });

    test('treats a missing rate as 1:1 instead of dropping the amount', () {
      expect(MoneyBag.fromJson({'JPY': 500}).convert({}), 500.0);
    });

    test('adds bags together and forgets currencies that cancel out', () {
      final merged = MoneyBag.fromJson({'USD': 50, 'INR': 300})
          .plus(MoneyBag.fromJson({'USD': -50, 'INR': 100}));
      expect(merged.byCurrency, {'INR': 400.0});
    });

    test('formats every currency it holds', () {
      expect(MoneyBag.fromJson({'USD': 50, 'INR': 300}).format(), '₹300 + \$50');
      expect(const MoneyBag.empty().isEmpty, isTrue);
    });

    test('rates parse to doubles whatever their JSON type', () {
      expect(MoneyBag.ratesFromJson({'usd': 80, 'eur': '92.5'}),
          {'USD': 80.0, 'EUR': 92.5});
    });
  });
}
