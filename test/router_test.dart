import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:splitllm/core/router/router.dart';

/// The public home page lives at `/`, not `/landing`. Previously `/` matched no
/// route at all and only worked by falling through to `onException`.
void main() {
  test('signed-out visitors get the landing page at /', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final router = container.read(routerProvider);
    expect(router.configuration.findMatch(Uri.parse('/')).isError, isFalse);
  });

  test('the old /landing URL still resolves for existing links', () {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final router = container.read(routerProvider);
    expect(router.configuration.findMatch(Uri.parse('/landing')).isError, isFalse);
  });

  test('the activity feed has a route', () => _expectRoute('/activity'));

  test('the credit-card list has a route', () => _expectRoute('/cards'));
}

/// The new screens are only reachable from the Account list, so a typo in a
/// path would fail silently at runtime rather than at build time.
void _expectRoute(String path) {
  final container = ProviderContainer();
  addTearDown(container.dispose);
  final router = container.read(routerProvider);
  expect(
    router.configuration.findMatch(Uri.parse(path)).isError,
    isFalse,
    reason: '$path should resolve to a route',
  );
}
