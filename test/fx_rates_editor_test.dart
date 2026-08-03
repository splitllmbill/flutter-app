import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:splitllm/core/widgets/fx_rates_editor.dart';

void main() {
  group('parseFxRates', () {
    test('reads numbers and numeric strings, upper-casing the code', () {
      expect(
        parseFxRates({'usd': 86.4, 'EUR': '92'}),
        {'USD': 86.4, 'EUR': 92.0},
      );
    });

    test('drops rates that cannot be used', () {
      // A zero or negative rate would make every converted amount wrong, and
      // an unparseable one would crash the editor.
      expect(parseFxRates({'USD': 0, 'EUR': -1, 'GBP': 'x', 'JPY': 0.55}),
          {'JPY': 0.55});
    });

    test('tolerates a missing or malformed map', () {
      expect(parseFxRates(null), isEmpty);
      expect(parseFxRates('nope'), isEmpty);
      expect(parseFxRates([]), isEmpty);
    });
  });

  group('FxRatesEditor', () {
    Widget wrap(Widget child) => MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: child)),
        );

    testWidgets('explains the consequence when no rates are set',
        (tester) async {
      await tester.pumpWidget(wrap(FxRatesEditor(
        baseCurrency: 'INR',
        rates: const {},
        onChanged: (_) {},
        helperText: 'helper',
      )));

      expect(
        find.textContaining('counted as INR'),
        findsOneWidget,
        reason: 'the empty state must say what happens without a rate',
      );
    });

    testWidgets('renders each rate in the direction it is entered',
        (tester) async {
      await tester.pumpWidget(wrap(FxRatesEditor(
        baseCurrency: 'INR',
        rates: const {'USD': 86.4},
        onChanged: (_) {},
        helperText: 'helper',
      )));

      expect(find.textContaining('1 USD = ₹86.4'), findsOneWidget);
    });

    testWidgets('removing a rate reports the table without it', (tester) async {
      Map<String, double>? updated;
      await tester.pumpWidget(wrap(FxRatesEditor(
        baseCurrency: 'INR',
        rates: const {'USD': 86.4, 'EUR': 92.0},
        onChanged: (next) => updated = next,
        helperText: 'helper',
      )));

      await tester.tap(find.byTooltip('Remove').first);
      await tester.pump();

      expect(updated, {'USD': 86.4});
    });
  });

  group('FxRateField', () {
    Widget wrap(Widget child) => MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: child)),
        );

    testWidgets('flags a pair with no saved rate', (tester) async {
      await tester.pumpWidget(wrap(FxRateField(
        controller: TextEditingController(),
        currency: 'USD',
        baseCurrency: 'INR',
        hasKnownRate: false,
      )));

      // The backend answers 1.0 for an unknown pair, so the UI has to say so
      // rather than let it look like a real rate.
      expect(find.textContaining('No saved rate for USD'), findsOneWidget);
    });

    testWidgets('previews what will actually be recorded', (tester) async {
      await tester.pumpWidget(wrap(FxRateField(
        controller: TextEditingController(text: '86.4'),
        currency: 'USD',
        baseCurrency: 'INR',
        hasKnownRate: true,
        amount: 10,
      )));

      expect(find.textContaining('Recorded as'), findsOneWidget);
      expect(find.textContaining('864'), findsOneWidget);
    });

    testWidgets('hides the preview until there is an amount and a rate',
        (tester) async {
      await tester.pumpWidget(wrap(FxRateField(
        controller: TextEditingController(),
        currency: 'USD',
        baseCurrency: 'INR',
        hasKnownRate: true,
        amount: 10,
      )));

      expect(find.textContaining('Recorded as'), findsNothing);
    });
  });
}
