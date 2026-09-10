import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitllm/features/landing/presentation/widgets/scroll_scene.dart';

const _contentKey = ValueKey('scene-content');
const _followingKey = ValueKey('following-section');
const _contentSize = Size(300, 120);

Future<ScrollController> _pumpScene(
  WidgetTester tester, {
  required bool isHero,
  required Size viewport,
  bool motionEnabled = true,
}) async {
  tester.view.physicalSize = viewport;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  final controller = ScrollController();
  addTearDown(controller.dispose);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        controller: controller,
        child: Column(
          children: [
            SizedBox(height: isHero ? 80 : viewport.height * 0.8),
            ScrollScene(
              controller: controller,
              motionEnabled: motionEnabled,
              accent: Colors.purple,
              isHero: isHero,
              child: SizedBox(
                height: 600,
                child: Align(
                  alignment: isHero ? Alignment.center : Alignment.topCenter,
                  child: const SizedBox(
                    key: _contentKey,
                    width: 300,
                    height: 120,
                    child: ColoredBox(color: Colors.white),
                  ),
                ),
              ),
            ),
            const SizedBox(key: _followingKey, height: 100),
            const SizedBox(height: 1800),
          ],
        ),
      ),
    ),
  ));
  // Scene geometry becomes available after its first layout. Flush the
  // post-frame refresh before measuring the visible, transformed child.
  await tester.pump();
  expect(tester.takeException(), isNull);
  return controller;
}

Future<void> _scrollTo(
  WidgetTester tester,
  ScrollController controller,
  double offset,
) async {
  controller.jumpTo(offset);
  await tester.pump();
  await tester.pump();
  expect(tester.takeException(), isNull);
}

void _expectSameBounds(Rect actual, Rect expected) {
  expect(actual.left, closeTo(expected.left, 0.01));
  expect(actual.top, closeTo(expected.top, 0.01));
  expect(actual.width, closeTo(expected.width, 0.01));
  expect(actual.height, closeTo(expected.height, 0.01));
}

void main() {
  for (final viewport in [const Size(390, 844), const Size(1000, 800)]) {
    testWidgets(
        'hero follows scroll reversibly without moving section anchors at '
        '${viewport.width.toInt()}px', (tester) async {
      final controller = await _pumpScene(
        tester,
        isHero: true,
        viewport: viewport,
      );
      final content = find.byKey(_contentKey);
      final following = find.byKey(_followingKey);
      final initial = tester.getRect(content);
      final followingTop = tester.getTopLeft(following).dy;
      final scrollExtent = controller.position.maxScrollExtent;
      expect(initial.size, _contentSize);

      await _scrollTo(tester, controller, 240);
      final scrolled = tester.getRect(content);
      expect(scrolled.width, lessThan(initial.width - 1));
      expect(scrolled.height, lessThan(initial.height));
      expect(scrolled.top, lessThan(initial.top));
      expect(scrolled.center.dx, closeTo(initial.center.dx, 0.01));
      expect(scrolled.overlaps(Offset.zero & viewport), isTrue);

      // A fixed native scroll offset produces a fixed picture, even after
      // enough time for a timer-driven entrance animation to have completed.
      await tester.pump(const Duration(seconds: 3));
      _expectSameBounds(tester.getRect(content), scrolled);
      expect(tester.binding.hasScheduledFrame, isFalse);
      expect(controller.offset, 240);
      expect(controller.position.maxScrollExtent, scrollExtent);
      expect(tester.getTopLeft(following).dy,
          closeTo(followingTop - controller.offset, 0.01));

      await _scrollTo(tester, controller, 0);
      _expectSameBounds(tester.getRect(content), initial);
      expect(tester.getTopLeft(following).dy, closeTo(followingTop, 0.01));
    });

    testWidgets(
        'entering panel opens continuously as it reaches the viewport at '
        '${viewport.width.toInt()}px', (tester) async {
      final controller = await _pumpScene(
        tester,
        isHero: false,
        viewport: viewport,
      );
      final content = find.byKey(_contentKey);
      final initial = tester.getRect(content);
      expect(initial.width, lessThan(_contentSize.width));
      expect(initial.overlaps(Offset.zero & viewport), isTrue);

      await _scrollTo(tester, controller, viewport.height * 0.25);
      final entering = tester.getRect(content);
      expect(entering.width, greaterThan(initial.width));
      expect(entering.width, lessThan(_contentSize.width));
      expect(entering.top, lessThan(initial.top));

      await _scrollTo(tester, controller, viewport.height * 0.6);
      final open = tester.getRect(content);
      expect(open.width, closeTo(_contentSize.width, 0.01));
      expect(open.height, closeTo(_contentSize.height, 0.01));
      expect(open.top, closeTo(viewport.height * 0.2, 0.01));

      await _scrollTo(tester, controller, viewport.height * 0.25);
      _expectSameBounds(tester.getRect(content), entering);
      await _scrollTo(tester, controller, 0);
      _expectSameBounds(tester.getRect(content), initial);
    });
  }

  for (final isHero in [true, false]) {
    testWidgets(
        'reduced motion preserves content scale and native scroll position '
        'for ${isHero ? 'hero' : 'entering panel'}', (tester) async {
      final controller = await _pumpScene(
        tester,
        isHero: isHero,
        viewport: const Size(1000, 800),
        motionEnabled: false,
      );
      final content = find.byKey(_contentKey);
      final initial = tester.getRect(content);
      expect(initial.size, _contentSize);

      for (final offset in [200.0, 480.0, 0.0]) {
        await _scrollTo(tester, controller, offset);
        final scrolled = tester.getRect(content);
        _expectSameBounds(scrolled, initial.shift(Offset(0, -offset)));
        await tester.pump(const Duration(seconds: 1));
        _expectSameBounds(tester.getRect(content), scrolled);
        expect(tester.binding.hasScheduledFrame, isFalse);
      }
    });
  }
}
