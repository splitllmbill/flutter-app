import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:splitllm/features/landing/presentation/landing_screen.dart';
import 'support/landing_fonts.dart';

const _heroHeadline = 'Good times.\nAll square.';
const _featuresHeadline = 'Less figuring it out.\nMore living it up.';
const _finalHeadline = 'Keep the memories.\nSplit the rest.';

Future<void> _pumpLanding(
  WidgetTester tester, {
  Size size = const Size(1440, 900),
  double textScale = 1,
  bool disableAnimations = false,
  bool accessibleNavigation = false,
  GoRouter? router,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  Widget withPreferences(BuildContext context, Widget? child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: disableAnimations,
          accessibleNavigation: accessibleNavigation,
        ),
        child: child!,
      );

  await tester.pumpWidget(
    ProviderScope(
      child: router == null
          ? MaterialApp(
              builder: withPreferences,
              home: const LandingScreen(),
            )
          : MaterialApp.router(
              builder: withPreferences,
              routerConfig: router,
            ),
    ),
  );
  // Ambient motion intentionally never settles. Give entry animations time
  // without waiting for the repeating animation controller to finish.
  await tester.pump(const Duration(seconds: 1));
  expect(tester.takeException(), isNull);
}

Future<void> _reveal(WidgetTester tester, Finder finder) async {
  await Scrollable.ensureVisible(tester.element(finder), alignment: 0.35);
  await tester.pump(const Duration(seconds: 1));
  expect(tester.takeException(), isNull);
}

GoRouter _testRouter() => GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => const LandingScreen(),
        ),
        GoRoute(
          path: '/login',
          builder: (context, state) => Scaffold(
            body: Text('Auth destination: ${state.uri}'),
          ),
        ),
      ],
    );

void main() {
  setUpAll(loadLandingFonts);
  const sizes = <String, Size>{
    'small mobile': Size(320, 740),
    'large phone': Size(414, 896),
    'tablet portrait': Size(768, 1024),
    'nav breakpoint': Size(1024, 768),
    'desktop': Size(1440, 900),
  };

  for (final entry in sizes.entries) {
    testWidgets('all sections render without overflow on ${entry.key}',
        (tester) async {
      await _pumpLanding(tester, size: entry.value);
      expect(find.text(_heroHeadline), findsOneWidget);

      for (final headline in [
        'One receipt. Zero typing.',
        _featuresHeadline,
        _finalHeadline,
      ]) {
        final target = find.text(headline);
        expect(target, findsOneWidget);
        await _reveal(tester, target);
        expect(
            tester.getRect(target).overlaps(Offset.zero & entry.value), isTrue);
      }
    });
  }

  testWidgets('mobile layout supports double-size text through the footer',
      (tester) async {
    await _pumpLanding(
      tester,
      size: const Size(390, 844),
      textScale: 2,
      disableAnimations: true,
    );

    for (final headline in [
      _heroHeadline,
      'One receipt. Zero typing.',
      _featuresHeadline,
      _finalHeadline,
    ]) {
      await _reveal(tester, find.text(headline));
    }
    await _reveal(tester, find.text('Privacy Policy'));
  });

  testWidgets('motion can be paused and resumed', (tester) async {
    await _pumpLanding(tester);
    expect(find.byTooltip('Pause animations'), findsOneWidget);

    await tester.tap(find.byTooltip('Pause animations'));
    await tester.pumpAndSettle();
    expect(find.byTooltip('Play animations'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isFalse);

    await tester.tap(find.byTooltip('Play animations'));
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byTooltip('Pause animations'), findsOneWidget);
    expect(tester.binding.hasScheduledFrame, isTrue);
  });

  for (final preference in ['disableAnimations', 'accessibleNavigation']) {
    testWidgets('$preference prevents continuous animation', (tester) async {
      await _pumpLanding(
        tester,
        disableAnimations: preference == 'disableAnimations',
        accessibleNavigation: preference == 'accessibleNavigation',
      );
      await tester.pumpAndSettle();
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(find.text(_heroHeadline), findsOneWidget);
    });
  }

  testWidgets('mobile walkthrough splits, settles, and replays the sample bill',
      (tester) async {
    await _pumpLanding(tester, size: const Size(390, 844));
    final demo = find.byKey(const ValueKey('split-demo'));
    Finder demoText(String text) => find.descendant(
          of: demo,
          matching: find.text(text),
        );

    expect(demoText('One receipt. Zero typing.'), findsOneWidget);
    expect(demoText(r'$126.00'), findsWidgets);
    await _reveal(tester, demoText('Split this bill'));
    await tester.tap(demoText('Split this bill'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(demoText('Everyone gets their share.'), findsOneWidget);
    expect(demoText(r'$31.50'), findsNWidgets(4));
    await _reveal(tester, demoText('Settle up'));
    await tester.tap(demoText('Settle up'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(demoText('All square. All good.'), findsOneWidget);
    await _reveal(tester, demoText('Replay demo'));
    await tester.tap(demoText('Replay demo'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(demoText('One receipt. Zero typing.'), findsOneWidget);
    expect(demoText('Split this bill'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  for (final destination in {
    'Get Started': '/login?mode=signup',
    'Log In': '/login',
  }.entries) {
    testWidgets('${destination.key} opens the correct auth mode',
        (tester) async {
      final router = _testRouter();
      addTearDown(router.dispose);
      await _pumpLanding(tester, router: router, disableAnimations: true);

      await tester.tap(find.text(destination.key).hitTestable().first);
      await tester.pumpAndSettle();

      expect(
          find.text('Auth destination: ${destination.value}'), findsOneWidget);
    });
  }

  testWidgets('desktop navigation scrolls to walkthrough and features',
      (tester) async {
    await _pumpLanding(tester, disableAnimations: true);
    final walkthrough = find.text('One receipt. Zero typing.');
    final before = tester.getTopLeft(walkthrough).dy;

    await tester.tap(find.text('How it works').hitTestable().first);
    await tester.pumpAndSettle();
    final after = tester.getTopLeft(walkthrough).dy;
    expect(after, lessThan(before));
    expect(after, inInclusiveRange(0, 900));

    await tester.tap(find.text('Features').hitTestable().first);
    await tester.pumpAndSettle();
    final featureTop = tester
        .getTopLeft(find.text('Made for real life.\nAnd everyone in yours.'))
        .dy;
    expect(featureTop, inInclusiveRange(0, 900));
    expect(tester.takeException(), isNull);
  });
}
