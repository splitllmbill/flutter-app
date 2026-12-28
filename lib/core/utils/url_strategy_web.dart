import 'package:flutter_web_plugins/url_strategy.dart';

/// Use path URLs (no `#`) so the router doesn't conflict with authentication callback
/// URLs. Web-only counterpart of `url_strategy_stub.dart`.
void configureUrlStrategy() {
  usePathUrlStrategy();
}
