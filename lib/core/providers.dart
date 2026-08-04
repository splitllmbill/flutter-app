import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'services/auth_service.dart';
import 'services/api_client.dart';

/// Auth service singleton provider.
final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService();
});

/// API client provider (depends on auth service).
final apiClientProvider = Provider<ApiClient>((ref) {
  final authService = ref.watch(authServiceProvider);
  return ApiClient(authService: authService);
});

/// Auth state stream.
final authStateProvider = StreamProvider<AppUser?>((ref) {
  final authService = ref.watch(authServiceProvider);
  return authService.authStateChanges;
});

/// Whether the user is authenticated.
final isAuthenticatedProvider = Provider<bool>((ref) {
  final authState = ref.watch(authStateProvider);
  return authState.whenOrNull(data: (user) => user != null) ?? false;
});

/// Key under which the login screen caches an invite code whose /db/signup
/// call could not run yet (email-confirmation signups return no session).
const pendingInviteCodeKey = 'pendingInviteCode';

/// Key under which a group invite link parks its join code while the visitor
/// signs in or signs up. The login screen sends them back to `/join/<code>`
/// afterwards, so following a group link ends in the group either way.
const pendingJoinCodeKey = 'pendingJoinCode';

/// Makes sure the signed-in user also exists in the backend before any
/// authenticated screen calls the API.
///
/// The login screen registers via /db/login, but two entry paths skip it
/// entirely: confirming a signup email (the link signs the user in and drops
/// them straight into the app) and an OAuth redirect. Those users reached the
/// app authenticated but unknown to Mongo, so every request failed with
/// "Invite code is required for registration" (HTTP 400).
final backendRegistrationProvider = FutureProvider<void>((ref) async {
  final isAuth = ref.watch(isAuthenticatedProvider);
  if (!isAuth) return;

  final api = ref.watch(apiClientProvider);
  final prefs = await SharedPreferences.getInstance();
  final pendingInvite = prefs.getString(pendingInviteCodeKey) ?? '';

  await api.post('/db/login', data: {
    if (pendingInvite.isNotEmpty) 'inviteCode': pendingInvite,
  });

  // Only clear once the backend has accepted it, so a failed attempt can be
  // retried on the next launch.
  await prefs.remove(pendingInviteCodeKey);
});

/// Fetch user account from backend (including role).
final userAccountProvider = FutureProvider<Map<String, dynamic>?>((ref) async {
  final isAuth = ref.watch(isAuthenticatedProvider);
  if (!isAuth) return null;
  final api = ref.watch(apiClientProvider);
  try {
    final res = await api.get('/db/user/account');
    return res.data as Map<String, dynamic>;
  } catch (_) {
    return null;
  }
});
