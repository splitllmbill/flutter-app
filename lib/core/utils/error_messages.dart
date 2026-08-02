import 'package:dio/dio.dart';

/// Turns an exception into something worth showing a user.
///
/// Interpolating a raw [DioException] into a SnackBar dumps a paragraph of
/// stack-trace-grade text ("RequestOptions.validateStatus was configured to
/// throw...") over the UI, so every user-facing catch block should route
/// through here instead of `'$e'`.
String friendlyError(Object error, {String fallback = 'Something went wrong. Please try again.'}) {
  if (error is! DioException) return fallback;

  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
      return 'The server took too long to respond. Please try again.';
    case DioExceptionType.connectionError:
      return 'Cannot reach the server. Check your internet connection.';
    case DioExceptionType.cancel:
      return 'Request cancelled.';
    default:
      break;
  }

  final status = error.response?.statusCode;
  // FastAPI puts the human-readable reason in `detail`; prefer it when the
  // backend bothered to write one.
  final detail = _detailOf(error.response?.data);
  if (detail != null && detail.isNotEmpty) return detail;

  switch (status) {
    case 401:
      return 'Your session has expired. Please sign in again.';
    case 403:
      return 'You do not have permission to do that.';
    case 404:
      return 'Not found.';
    case 429:
      return 'Too many requests. Please wait a moment and try again.';
    default:
      if (status != null && status >= 500) {
        return 'The server ran into a problem. Please try again shortly.';
      }
      return fallback;
  }
}

String? _detailOf(dynamic data) {
  if (data is Map && data['detail'] != null) {
    final detail = data['detail'];
    // Pydantic validation errors arrive as a list of objects, which are not
    // worth showing raw.
    if (detail is String) return detail;
    return null;
  }
  return null;
}
