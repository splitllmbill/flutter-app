import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../constants/constants.dart';
import 'auth_service.dart';

/// Dio-based HTTP client with Firebase Auth token injection.
class ApiClient {
  late final Dio _dio;
  final AuthService _authService;
  VoidCallback? onUnauthorized;

  /// Called with the server's account status ('pending' or 'inactive') when a
  /// request is refused because the account is not active. Signing out would
  /// be wrong here — the session is fine, the account is the problem — so this
  /// hands off to whoever can show the right screen. See app.dart.
  void Function(String status)? onAccountBlocked;

  ApiClient({
    required AuthService authService,
    this.onUnauthorized,
  }) : _authService = authService {
    _dio = Dio(
      BaseOptions(
        baseUrl: AppConstants.apiBaseUrl,
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
        headers: {
          'Content-Type': 'application/json',
          'Cache-Control': 'no-cache, no-store, must-revalidate',
        },
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: _onRequest,
        onError: _onError,
      ),
    );

    if (kDebugMode) {
      _dio.interceptors.add(
        LogInterceptor(
          requestBody: true,
          responseBody: true,
        ),
      );
    }
  }

  Future<void> _onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    try {
      final token = await _authService.getIdToken();
      if (token != null) {
        options.headers['Authorization'] = 'Bearer $token';
      }
    } catch (e) {
      debugPrint('Failed to get auth token: $e');
    }
    handler.next(options);
  }

  void _onError(DioException err, ErrorInterceptorHandler handler) {
    if (err.response?.statusCode == 401) {
      final path = err.requestOptions.path;
      // Do not force logout if the 401 came from login/signup routes
      if (!path.contains('/login') && !path.contains('/signup')) {
        _authService.signOut();
        onUnauthorized?.call();
      }
    }

    // A gated account: pending an invite code, or switched off by an admin.
    // The backend names which in a header so this does not have to read prose.
    // /db/activate is exempt — it is the way *out* of that state, and its own
    // 403 means the code was refused, which its caller reports itself.
    final status = err.response?.headers.value('x-account-status');
    if (err.response?.statusCode == 403 &&
        status != null &&
        !err.requestOptions.path.contains('/activate')) {
      onAccountBlocked?.call(status);
    }

    handler.next(err);
  }

  // --- HTTP Methods ---

  Future<Response> get(
    String path, {
    Map<String, dynamic>? queryParameters,
  }) {
    return _dio.get(path, queryParameters: queryParameters);
  }

  Future<Response> post(
    String path, {
    dynamic data,
    bool jsonBody = true,
  }) {
    return _dio.post(
      path,
      data: data,
      options: jsonBody ? null : Options(contentType: 'multipart/form-data'),
    );
  }

  Future<Response> put(
    String path, {
    dynamic data,
  }) {
    return _dio.put(path, data: data);
  }

  Future<Response> delete(
    String path, {
    dynamic data,
    Map<String, dynamic>? queryParameters,
  }) {
    return _dio.delete(path, data: data, queryParameters: queryParameters);
  }
}
