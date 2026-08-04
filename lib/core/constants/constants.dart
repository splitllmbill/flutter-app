import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_dotenv/flutter_dotenv.dart';

/// Constants used throughout the application.
///
/// Runtime configuration (Supabase, API base URL) is resolved at startup from,
/// in order of precedence:
///   1. the bundled `.env` file (loaded in `main()` via `flutter_dotenv`),
///   2. a compile-time `--dart-define=KEY=value`,
///   3. a built-in default (suitable for local development).
///
/// This means you can change Supabase / API settings by editing `.env` (or the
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
  static const String _defineSupabaseUrl =
      String.fromEnvironment('SUPABASE_URL');
  static const String _defineSupabaseAnonKey =
      String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Backend API base URL.
  static String get apiBaseUrl => _env('API_BASE_URL', _defineApiBaseUrl, '');

  /// Supabase project URL.
  static String get supabaseUrl => _env('SUPABASE_URL', _defineSupabaseUrl, '');

  /// Supabase publishable / anon key (public by design; protected by RLS).
  static String get supabaseAnonKey =>
      _env('SUPABASE_ANON_KEY', _defineSupabaseAnonKey, '');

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
