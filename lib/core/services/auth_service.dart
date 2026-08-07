import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:supabase_flutter/supabase_flutter.dart';

/// App user mapping
class AppUser {
  final String uid;
  final String email;
  final String? displayName;

  AppUser({
    required this.uid,
    required this.email,
    this.displayName,
  });

  factory AppUser.fromSupabaseUser(User user) {
    return AppUser(
      uid: user.id,
      email: user.email ?? '',
      displayName: user.userMetadata?['full_name'] ?? user.userMetadata?['name'],
    );
  }
}

/// Supabase Authentication service abstraction.
class AuthService {
  final SupabaseClient _supabase = Supabase.instance.client;

  /// Custom URL scheme registered in AndroidManifest.xml and Info.plist.
  /// Mobile OAuth/recovery links deep-link back into the app with it; each
  /// full URL must be allowlisted in Supabase → Auth → URL Configuration.
  static const String _mobileScheme = 'com.splitllm.app';

  /// Stream of auth state changes.
  Stream<AppUser?> get authStateChanges {
    return _supabase.auth.onAuthStateChange.map((event) {
      final session = event.session;
      if (session == null) {
        return null;
      }
      return AppUser.fromSupabaseUser(session.user);
    });
  }

  /// Current user.
  AppUser? get currentUser {
    final user = _supabase.auth.currentUser;
    return user != null ? AppUser.fromSupabaseUser(user) : null;
  }

  /// Whether user is logged in.
  bool get isLoggedIn => _supabase.auth.currentUser != null;

  /// In-flight refresh, so a screen firing several requests at once does not
  /// start several competing token refreshes.
  Future<Session?>? _refreshInFlight;

  /// Get Supabase JWT token for API calls.
  ///
  /// Access tokens last an hour and the client refreshes them on a timer, but
  /// a device that was asleep — or a browser tab restored from cache — wakes
  /// with a token that already expired. Sending it earns a 401, and the API
  /// client reads a 401 as "sign out", so people got logged out for no reason.
  /// Refreshing first turns that into a non-event.
  Future<String?> getIdToken({bool forceRefresh = false}) async {
    final session = _supabase.auth.currentSession;
    if (session == null) return null;

    if (forceRefresh || session.isExpired) {
      final refreshed = await _refreshSession();
      return (refreshed ?? session).accessToken;
    }
    return session.accessToken;
  }

  Future<Session?> _refreshSession() async {
    _refreshInFlight ??= _supabase.auth
        .refreshSession()
        .then((response) => response.session)
        // A refresh token that is genuinely dead leaves the stale token in
        // play; the resulting 401 then signs out for real.
        .catchError((_) => _supabase.auth.currentSession)
        .whenComplete(() => _refreshInFlight = null);
    return _refreshInFlight;
  }

  /// Remember the email to pre-fill next time ("remember me").
  static const String rememberedEmailKey = 'rememberedEmail';

  /// Sign in with email and password.
  Future<AuthResponse> signInWithEmail({
    required String email,
    required String password,
  }) async {
    return await _supabase.auth.signInWithPassword(
      email: email,
      password: password,
    );
  }

  /// Sign up with email and password.
  Future<AuthResponse> signUpWithEmail({
    required String email,
    required String password,
    String? displayName,
  }) async {
    return await _supabase.auth.signUp(
      email: email,
      password: password,
      data: displayName != null ? {'full_name': displayName} : null,
    );
  }

  /// Sign in with Google (OAuth).
  Future<bool> signInWithGoogle() async {
    return await _supabase.auth.signInWithOAuth(
      OAuthProvider.google,
      // Web: no redirect → Supabase uses the project's Site URL. Mobile: the
      // browser hands control back to the app via the custom scheme.
      redirectTo: kIsWeb ? null : '$_mobileScheme://login-callback',
      authScreenLaunchMode:
          kIsWeb ? LaunchMode.platformDefault : LaunchMode.externalApplication,
    );
  }

  /// Send password reset email.
  Future<void> sendPasswordResetEmail(String email) async {
    await _supabase.auth.resetPasswordForEmail(
      email,
      // On mobile the recovery link re-opens the app; app.dart listens for
      // AuthChangeEvent.passwordRecovery and routes to the account screen.
      redirectTo: kIsWeb ? null : '$_mobileScheme://reset-password',
    );
  }

  /// Update password (requires recent auth).
  Future<void> updatePassword(String newPassword) async {
    await _supabase.auth.updateUser(UserAttributes(password: newPassword));
  }

  /// Sign out.
  Future<void> signOut() async {
    await _supabase.auth.signOut();
  }
}

/// Custom exception mapping to old FirebaseAuthException so UI code still works
class FirebaseAuthException implements Exception {
  final String code;
  final String message;

  FirebaseAuthException({required this.code, required this.message});

  @override
  String toString() => 'FirebaseAuthException($code): $message';
}
