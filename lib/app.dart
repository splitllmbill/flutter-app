import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/providers.dart';
import 'core/router/router.dart';
import 'core/utils/app_theme.dart';

import 'package:supabase_flutter/supabase_flutter.dart';

class SplitLLMApp extends ConsumerStatefulWidget {
  const SplitLLMApp({super.key});

  @override
  ConsumerState<SplitLLMApp> createState() => _SplitLLMAppState();
}

class _SplitLLMAppState extends ConsumerState<SplitLLMApp> {
  @override
  void initState() {
    super.initState();

    // Any request refused because the account is gated lands here. A session
    // that was fine a moment ago can be switched off by an admin mid-use, and
    // this catches that on the very next request rather than leaving a
    // dead-looking screen.
    ref.read(apiClientProvider).onAccountBlocked = (_) {
      final router = ref.read(routerProvider);
      // routeInformationProvider rather than GoRouter.state: it is always
      // readable, including before the first route has been resolved.
      if (router.routeInformationProvider.value.uri.path ==
          '/complete-signup') {
        return;
      }
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => router.go('/complete-signup'),
      );
    };

    Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      if (data.event == AuthChangeEvent.passwordRecovery) {
        // When recovering password, the user is signed in and should be redirected to the account screen
        // to update their password. We wait for a frame to let GoRouter finish its initial redirect.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          ref.read(routerProvider).go('/user-account');
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'SplitLLM',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.darkTheme,
      routerConfig: router,
    );
  }
}
