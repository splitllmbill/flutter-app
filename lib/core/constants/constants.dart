import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Constants used throughout the application.
///
/// Runtime configuration (Firebase, API base URL) is resolved at startup from,
/// in order of precedence:
///   1. the bundled `.env` file (loaded in `main()` via `flutter_dotenv`),
///   2. a compile-time `--dart-define=KEY=value`,
///   3. a built-in default (suitable for local development).
///
/// This means you can change Firebase / API settings by editing `.env` (or the
/// host's environment variables) without touching Dart code.
class AppConstants {
  AppConstants._();

  /// App name.
  static const String appName = 'SplitLLM';

  /// Reads [key] from `.env`, falling back to a `--dart-define` value, then to
  /// [fallback]. Safe to call even if `.env` was never loaded.
  static String _env(String key, String fromDefine, String fallback) {
    final fromFile = dotenv.maybeGet(key);
    if (fromFile != null && fromFile.isNotEmpty) return fromFile;
    if (fromDefine.isNotEmpty) return fromDefine;
    return fallback;
  }

  // --dart-define fallbacks (compile-time). Empty unless explicitly provided.
  static const String _defineApiBaseUrl =
      String.fromEnvironment('API_BASE_URL');
  /// Backend API base URL.
  static String get apiBaseUrl => _env('API_BASE_URL', _defineApiBaseUrl, '');
  static const _firebaseDefines = <String, String>{
    'FIREBASE_API_KEY': String.fromEnvironment('FIREBASE_API_KEY'),
    'FIREBASE_ANDROID_API_KEY': String.fromEnvironment('FIREBASE_ANDROID_API_KEY'),
    'FIREBASE_IOS_API_KEY': String.fromEnvironment('FIREBASE_IOS_API_KEY'),
    'FIREBASE_AUTH_DOMAIN': String.fromEnvironment('FIREBASE_AUTH_DOMAIN'),
    'FIREBASE_PROJECT_ID': String.fromEnvironment('FIREBASE_PROJECT_ID'),
    'FIREBASE_MESSAGING_SENDER_ID': String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID'),
    'FIREBASE_STORAGE_BUCKET': String.fromEnvironment('FIREBASE_STORAGE_BUCKET'),
    'FIREBASE_WEB_APP_ID': String.fromEnvironment('FIREBASE_WEB_APP_ID'),
    'FIREBASE_ANDROID_APP_ID': String.fromEnvironment('FIREBASE_ANDROID_APP_ID'),
    'FIREBASE_IOS_APP_ID': String.fromEnvironment('FIREBASE_IOS_APP_ID'),
    'GOOGLE_WEB_CLIENT_ID': String.fromEnvironment('GOOGLE_WEB_CLIENT_ID'),
    'GOOGLE_IOS_CLIENT_ID': String.fromEnvironment('GOOGLE_IOS_CLIENT_ID'),
  };
  static String firebaseValue(String key) => _env(key, _firebaseDefines[key] ?? '', '');
  static String get googleWebClientId => firebaseValue('GOOGLE_WEB_CLIENT_ID');
  static String get googleIosClientId => firebaseValue('GOOGLE_IOS_CLIENT_ID');

  static const String _defineWebBaseUrl = String.fromEnvironment('WEB_BASE_URL');

  /// Public origin of the web app, used to build shareable links.
  ///
  /// On web the app already knows where it is served from, so the running
  /// origin wins — otherwise a link copied from a staging deploy would point
  /// at production. Native builds have no such origin and fall back to the
  /// configured one.
  static String get webBaseUrl {
    final configured = _env('WEB_BASE_URL', _defineWebBaseUrl, '');
    if (configured.isNotEmpty) return _stripTrailingSlash(configured);
    if (kIsWeb) return _stripTrailingSlash(Uri.base.origin);
    return 'https://splitllm.com';
  }

  static String _stripTrailingSlash(String url) =>
      url.endsWith('/') ? url.substring(0, url.length - 1) : url;

  /// Link that opens signup with [inviteCode] already filled in.
  static String inviteLink(String inviteCode) => '$webBaseUrl/i/$inviteCode';

  /// Link that lets someone join a group, signing up first if they need to.
  ///
  /// [inviteCode] is the sharer's own friend code, carried along so that a
  /// visitor who has to sign up is credited to them — the group code alone
  /// would only say "came from this group", not who invited them. It is
  /// ignored for visitors who already have an account.
  static String groupJoinLink(String joinCode, {String inviteCode = ''}) {
    final base = '$webBaseUrl/join/$joinCode';
    return inviteCode.isEmpty ? base : '$base?invite=$inviteCode';
  }

  /// Date formats.
  static const String dateFormatShort = 'dd MMM yyyy';
  static const String dateFormatTransaction = 'dd MMM';
}
