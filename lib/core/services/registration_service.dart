import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'auth_service.dart';

/// Result of checking an invite code before an account exists.
class InviteCheck {
  final bool valid;

  /// False only while the very first account on the instance is being made.
  final bool required;

  /// Name of the person whose code this is, when it is a personal invite.
  final String invitedBy;

  /// Name of the group, when the code is a group join link.
  final String groupName;
  final String? reason;

  const InviteCheck({
    required this.valid,
    this.required = true,
    this.invitedBy = '',
    this.groupName = '',
    this.reason,
  });

  factory InviteCheck.fromJson(Map<String, dynamic> json) => InviteCheck(
        valid: json['valid'] == true,
        required: json['required'] != false,
        invitedBy: json['invitedBy']?.toString() ?? '',
        groupName: json['groupName']?.toString() ?? '',
        reason: json['reason']?.toString(),
      );

  /// What to show once a code has been accepted.
  String get description {
    if (groupName.isNotEmpty) return 'Joining $groupName';
    if (invitedBy.isNotEmpty) return 'Invited by $invitedBy';
    return 'Invite code accepted';
  }
}

/// The three states an account can be in on the server. Anything other than
/// [active] closes every data route, so the app has to act on it.
class AccountStatus {
  static const String active = 'active';

  /// Signed in, but never supplied an invite code. Fixable by the person.
  static const String pending = 'pending';

  /// Switched off by an admin. Only an admin can undo it.
  static const String inactive = 'inactive';
}

enum RegistrationOutcome {
  registered,

  /// The account exists but is parked until an invite code is redeemed.
  needsInvite,

  /// An admin switched this account off; an invite code will not help.
  deactivated,
  failed,
}

class RegistrationResult {
  final RegistrationOutcome outcome;
  final String? message;

  const RegistrationResult(this.outcome, {this.message});

  bool get isRegistered => outcome == RegistrationOutcome.registered;

  /// Signed in, but held at the door — the app must not carry on to /home.
  bool get isBlocked =>
      outcome == RegistrationOutcome.needsInvite ||
      outcome == RegistrationOutcome.deactivated;

  /// Reads the account the backend just handed back. Signing up without a
  /// code is no longer an error — it returns a pending account instead — so
  /// the status is what decides whether registration actually finished.
  factory RegistrationResult.fromAccount(dynamic data) {
    final status = data is Map ? '${data['status'] ?? AccountStatus.active}' : '';
    switch (status) {
      case AccountStatus.pending:
        return const RegistrationResult(RegistrationOutcome.needsInvite,
            message: 'An invite code is required to finish setting up.');
      case AccountStatus.inactive:
        return const RegistrationResult(RegistrationOutcome.deactivated,
            message:
                'This account has been deactivated. Contact an administrator.');
      default:
        return const RegistrationResult(RegistrationOutcome.registered);
    }
  }
}

/// Bridges Supabase auth and the SplitLLM account behind it.
///
/// Signing in only proves who you are; the account itself is created by the
/// backend, and (except for the first user on an instance) that needs an invite
/// code. Google sign-in makes this awkward because the OAuth redirect throws
/// away whatever was on screen, so the code is stashed before leaving and
/// replayed once the session comes back.
class RegistrationService {
  static const String _inviteKey = 'pendingInviteCode';
  static const String _joinKey = 'pendingJoinCode';

  final ApiClient _api;
  final AuthService _auth;

  RegistrationService({required ApiClient api, required AuthService auth})
      : _api = api,
        _auth = auth;

  Future<void> rememberInviteCode(String code) async {
    final prefs = await SharedPreferences.getInstance();
    if (code.trim().isEmpty) {
      await prefs.remove(_inviteKey);
    } else {
      await prefs.setString(_inviteKey, code.trim().toUpperCase());
    }
  }

  Future<String> pendingInviteCode() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_inviteKey) ?? '';
  }

  Future<void> clearInviteCode() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_inviteKey);
  }

  /// A group link followed before signing in, resumed once there is an account.
  Future<void> rememberJoinCode(String code) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_joinKey, code.trim().toUpperCase());
  }

  Future<String> takePendingJoinCode() async {
    final prefs = await SharedPreferences.getInstance();
    final code = prefs.getString(_joinKey) ?? '';
    await prefs.remove(_joinKey);
    return code;
  }

  /// Check a code up front, so nobody is bounced *after* a trip through Google.
  Future<InviteCheck> checkInviteCode(String code) async {
    try {
      final response = await _api.get(
        '/db/invite/validate',
        queryParameters: {'code': code.trim()},
      );
      return InviteCheck.fromJson(Map<String, dynamic>.from(response.data));
    } catch (_) {
      // Unreachable backend is not the user's fault: let the signup attempt
      // itself be the judge rather than blocking on a failed pre-check.
      return const InviteCheck(valid: true);
    }
  }

  /// Ensure the signed-in identity has a SplitLLM account behind it.
  Future<RegistrationResult> ensureRegistered({String? inviteCode}) async {
    final user = _auth.currentUser;
    if (user == null) {
      return const RegistrationResult(RegistrationOutcome.failed,
          message: 'Not signed in');
    }

    final invite = (inviteCode ?? await pendingInviteCode()).trim();
    try {
      final response = await _api.post('/db/login', data: {
        'email': user.email,
        if (invite.isNotEmpty) 'inviteCode': invite,
      });
      final result = RegistrationResult.fromAccount(response.data);
      // Keep a code that has not been spent yet, so a retry can still use it.
      if (result.isRegistered) await clearInviteCode();
      return result;
    } on DioException catch (e) {
      final detail =
          e.response?.data is Map ? '${e.response?.data['detail']}' : '';
      if (e.response?.statusCode == 400 &&
          detail.toLowerCase().contains('invite')) {
        return RegistrationResult(RegistrationOutcome.needsInvite,
            message: detail);
      }
      return RegistrationResult(RegistrationOutcome.failed, message: detail);
    } catch (e) {
      return RegistrationResult(RegistrationOutcome.failed,
          message: e.toString());
    }
  }

  /// Redeem an invite code for an account that was created without one.
  ///
  /// Separate from [registerNewAccount] because the account already exists by
  /// this point — all that is missing is the code that unlocks it.
  Future<RegistrationResult> activate(String inviteCode) async {
    try {
      final response =
          await _api.post('/db/activate', data: {'inviteCode': inviteCode});
      final result = RegistrationResult.fromAccount(response.data);
      if (result.isRegistered) await clearInviteCode();
      return result;
    } on DioException catch (e) {
      final detail =
          e.response?.data is Map ? '${e.response?.data['detail']}' : '';
      if (e.response?.statusCode == 403) {
        return RegistrationResult(RegistrationOutcome.deactivated,
            message: detail);
      }
      return RegistrationResult(RegistrationOutcome.needsInvite,
          message: detail.isEmpty ? 'That invite code is not valid' : detail);
    }
  }

  /// The account's current status, straight from the server.
  ///
  /// Null means the question could not be answered — unreachable backend, no
  /// account yet. Callers must not read that as "active": the gate screen
  /// bounces active accounts to /home, and a failed check that claimed
  /// "active" would bounce them into a 403 and straight back here, forever.
  Future<String?> accountStatus() async {
    try {
      final response = await _api.get('/db/user/account');
      final data = response.data;
      if (data is Map) return '${data['status'] ?? AccountStatus.active}';
    } catch (_) {
      // Fall through to null.
    }
    return null;
  }

  /// Register a brand-new email/password account.
  Future<RegistrationResult> registerNewAccount({
    required String email,
    required String name,
    required String password,
    required String inviteCode,
  }) async {
    try {
      final response = await _api.post('/db/signup', data: {
        'email': email,
        'name': name,
        'password': password,
        'inviteCode': inviteCode,
      });
      final result = RegistrationResult.fromAccount(response.data);
      if (result.isRegistered) await clearInviteCode();
      return result;
    } on DioException catch (e) {
      final detail =
          e.response?.data is Map ? '${e.response?.data['detail']}' : '';
      if (e.response?.statusCode == 400 &&
          detail.toLowerCase().contains('invite')) {
        return RegistrationResult(RegistrationOutcome.needsInvite,
            message: detail);
      }
      // Anything else is transient: the first login will finish registration
      // from the invite code kept in storage.
      return RegistrationResult(RegistrationOutcome.failed, message: detail);
    }
  }
}
