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
}
