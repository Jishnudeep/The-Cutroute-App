enum ApiErrorKind {
  offline,
  timeout,
  unauthorized,
  validation,
  server,
  unknown,
}

class ApiException implements Exception {
  final int statusCode;
  final String message;
  final ApiErrorKind? _kind;

  const ApiException(this.statusCode, this.message, {ApiErrorKind? kind})
    : _kind = kind;

  const ApiException.offline([this.message = 'No connection.'])
    : statusCode = 0,
      _kind = ApiErrorKind.offline;

  const ApiException.timeout([this.message = 'Request timed out.'])
    : statusCode = 0,
      _kind = ApiErrorKind.timeout;

  const ApiException.unauthorized([this.message = 'Unauthorized'])
    : statusCode = 401,
      _kind = ApiErrorKind.unauthorized;

  const ApiException.validation(this.message, {this.statusCode = 422})
    : _kind = ApiErrorKind.validation;

  const ApiException.server([
    this.message = 'Server error',
    this.statusCode = 500,
  ]) : _kind = ApiErrorKind.server;

  ApiErrorKind get kind {
    if (_kind != null) return _kind;
    if (statusCode == 401) return ApiErrorKind.unauthorized;
    if (statusCode == 400 || statusCode == 422) return ApiErrorKind.validation;
    if (statusCode >= 500) return ApiErrorKind.server;
    return ApiErrorKind.unknown;
  }

  String get userMessage {
    switch (kind) {
      case ApiErrorKind.offline:
        return 'No connection. Check your internet and try again.';
      case ApiErrorKind.timeout:
        return 'That took too long. Check your connection and try again.';
      case ApiErrorKind.unauthorized:
        return 'Your session ended. Please sign in again.';
      case ApiErrorKind.validation:
        final trimmed = message.trim();
        return trimmed.isNotEmpty
            ? trimmed
            : 'Please check what you entered and try again.';
      case ApiErrorKind.server:
        return 'Something went wrong on our side. Please try again in a moment.';
      case ApiErrorKind.unknown:
        // Keep user-worded 4xx messages such as 409 conflicts.
        if (statusCode >= 400 &&
            statusCode < 500 &&
            message.trim().isNotEmpty) {
          return message.trim();
        }
        return 'Something went wrong. Please try again.';
    }
  }

  @override
  String toString() => 'ApiException($statusCode): $message';
}

String userMessageFor(Object error) {
  if (error is ApiException) {
    return error.userMessage;
  }
  return 'Something went wrong. Please try again.';
}
