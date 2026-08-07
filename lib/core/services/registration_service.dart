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

enum RegistrationOutcome { registered, needsInvite, failed }

class RegistrationResult {
  final RegistrationOutcome outcome;
  final String? message;

  const RegistrationResult(this.outcome, {this.message});

  bool get isRegistered => outcome == RegistrationOutcome.registered;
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
      await _api.post('/db/login', data: {
        'email': user.email,
        if (invite.isNotEmpty) 'inviteCode': invite,
      });
      await clearInviteCode();
      return const RegistrationResult(RegistrationOutcome.registered);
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

  /// Register a brand-new email/password account.
  Future<RegistrationResult> registerNewAccount({
    required String email,
    required String name,
    required String password,
    required String inviteCode,
  }) async {
    try {
      await _api.post('/db/signup', data: {
        'email': email,
        'name': name,
        'password': password,
        'inviteCode': inviteCode,
      });
      await clearInviteCode();
      return const RegistrationResult(RegistrationOutcome.registered);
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
