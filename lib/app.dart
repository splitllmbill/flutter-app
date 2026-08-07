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
  bool _completingRegistration = false;

  @override
  void initState() {
    super.initState();

    // Any request refused because the account is gated lands here. It is a
    // backstop for the routing below: a session that was fine a moment ago can
    // be switched off by an admin mid-use, and this catches that on the very
    // next request rather than leaving a dead-looking screen.
    ref.read(apiClientProvider).onAccountBlocked = (_) {
      final router = ref.read(routerProvider);
      // routeInformationProvider rather than GoRouter.state: it is always
      // readable, including before the first route has been resolved.
      final here = router.routeInformationProvider.value.uri.path;
      if (here == '/complete-signup') return;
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
        return;
      }

      // A session can appear without any screen of ours in the loop — an OAuth
      // redirect comes back into a freshly-booted app. This is where the
      // backend account gets created (or the invite code gets asked for).
      final arrived = data.event == AuthChangeEvent.signedIn ||
          data.event == AuthChangeEvent.initialSession;
      if (arrived && data.session != null) {
        _completeRegistration();
      }
    });
  }

  Future<void> _completeRegistration() async {
    if (_completingRegistration) return;
    _completingRegistration = true;
    try {
      final registration = ref.read(registrationServiceProvider);
      final result = await registration.ensureRegistered();
      if (!mounted) return;
      final router = ref.read(routerProvider);

      if (result.isBlocked) {
        // Either signed in with no usable invite code, or switched off by an
        // admin. The one screen handles both and works out which from the
        // account itself.
        WidgetsBinding.instance.addPostFrameCallback(
          (_) => router.go('/complete-signup'),
        );
        return;
      }
      if (result.isRegistered) {
        // Resume a group link that was opened before signing in.
        final joinCode = await registration.takePendingJoinCode();
        if (joinCode.isNotEmpty && mounted) {
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => router.go('/join/$joinCode'),
          );
        }
      }
    } finally {
      _completingRegistration = false;
    }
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
