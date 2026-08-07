import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'services/auth_service.dart';
import 'services/api_client.dart';
import 'services/category_suggester.dart';
import 'services/registration_service.dart';

/// Auth service singleton provider.
final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService();
});

/// API client provider (depends on auth service).
final apiClientProvider = Provider<ApiClient>((ref) {
  final authService = ref.watch(authServiceProvider);
  return ApiClient(authService: authService);
});

/// Guesses expense categories from their titles.
final categorySuggesterProvider = Provider<CategorySuggester>((ref) {
  return CategorySuggester(ref.watch(apiClientProvider));
});

/// Turns a Supabase session into a SplitLLM account (invite codes included).
final registrationServiceProvider = Provider<RegistrationService>((ref) {
  return RegistrationService(
    api: ref.watch(apiClientProvider),
    auth: ref.watch(authServiceProvider),
  );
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
