import 'package:dio/dio.dart';

import 'api_client.dart';

/// The three states an account can be in on the server.
///
/// Anything other than [active] closes every data route, so the app has to act
/// on it rather than letting request after request fail.
class AccountStatus {
  static const String active = 'active';

  /// Signed in, but never supplied an invite code. The person can fix this
  /// themselves by redeeming one.
  static const String pending = 'pending';

  /// Switched off by an admin. Only an admin can undo it.
  static const String inactive = 'inactive';

  /// Whether this status blocks the app.
  static bool blocks(String? status) =>
      status != null && status.isNotEmpty && status != active;
}

/// Reads and clears the gate on an account that cannot use the app yet.
class AccountGate {
  final ApiClient _api;

  const AccountGate(this._api);

  /// The account's current status.
  ///
  /// Null means the question could not be answered — unreachable backend, no
  /// account yet. Callers must not read that as "active": the gate screen
  /// sends active accounts to /home, and a failed check claiming "active"
  /// would bounce them into a 403 and straight back here, forever.
  Future<String?> status() async {
    try {
      final response = await _api.get('/db/user/account');
      final data = response.data;
      if (data is Map) return '${data['status'] ?? AccountStatus.active}';
    } catch (_) {
      // Fall through to null.
    }
    return null;
  }

  /// Check a code before spending it, so a typo costs nothing.
  ///
  /// Deliberately unauthenticated on the server: with Google sign-in the code
  /// has to be checked before the OAuth redirect, when there is no session.
  /// Returns null when the code is good, or the reason it is not.
  Future<String?> validate(String code) async {
    try {
      final response = await _api.get(
        '/db/invite/validate',
        queryParameters: {'code': code.trim()},
      );
      final data = response.data;
      if (data is Map && data['valid'] != true) {
        return '${data['reason'] ?? 'That invite code is not valid'}';
      }
    } catch (_) {
      // An unreachable backend is not the user's fault — let the redeem
      // attempt itself be the judge rather than blocking on a failed check.
    }
    return null;
  }

  /// Redeem an invite code for an account parked as pending.
  ///
  /// Returns null on success, or the reason it was refused.
  Future<String?> activate(String code) async {
    try {
      await _api.post('/db/activate', data: {'inviteCode': code.trim()});
      return null;
    } on DioException catch (e) {
      final detail =
          e.response?.data is Map ? '${e.response?.data['detail']}' : '';
      return detail.isEmpty ? 'Could not redeem that invite code' : detail;
    }
  }
}
