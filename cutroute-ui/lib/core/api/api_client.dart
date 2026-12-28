import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import '../../features/auth/auth_controller.dart';
import 'api_config.dart';
import 'api_exception.dart';
import 'token_store.dart';

typedef TimezoneProvider = Future<String> Function();

/// Resolves the device's IANA timezone identifier via `flutter_timezone`,
/// logging and falling back to `'UTC'` if the platform lookup fails.
Future<String> defaultTimezoneProvider() async {
  try {
    final info = await FlutterTimezone.getLocalTimezone();
    final identifier = info.identifier.trim();
    if (identifier.isEmpty) {
      debugPrint(
        'Local timezone lookup returned empty identifier; falling back to UTC.',
      );
      return 'UTC';
    }
    return identifier;
  } catch (e) {
    debugPrint('Failed to resolve local timezone ($e); falling back to UTC.');
    return 'UTC';
  }
}

class _DelegatingHttpClientAdapter implements HttpClientAdapter {
  final HttpClientAdapter Function() _getAdapter;

  _DelegatingHttpClientAdapter(this._getAdapter);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => _getAdapter().fetch(options, requestStream, cancelFuture);

  @override
  void close({bool force = false}) {}
}

class ApiClient {
  static const Duration connectTimeout = Duration(seconds: 10);
  static const Duration sendTimeout = Duration(seconds: 20);
  static const Duration receiveTimeout = Duration(seconds: 20);

  static final Object _timeoutSentinel = Object();

  final Dio dio;
  final TokenStore store;
  final Future<Tokens> Function(String refresh) refresh;
  final void Function() onSignedOut;
  final TimezoneProvider _timezoneProvider;

  Future<Tokens>? _refreshFuture;
  Future<String>? _timezoneFuture;

  late final Dio _bareDio =
      Dio(
          BaseOptions(
            baseUrl: dio.options.baseUrl,
            connectTimeout: dio.options.connectTimeout,
            sendTimeout: dio.options.sendTimeout,
            receiveTimeout: dio.options.receiveTimeout,
          ),
        )
        ..httpClientAdapter = _DelegatingHttpClientAdapter(
          () => dio.httpClientAdapter,
        );

  Future<String> _resolveTimezone() {
    return _timezoneFuture ??= _timezoneProvider();
  }

  ApiClient({
    required this.dio,
    required this.store,
    required this.refresh,
    required this.onSignedOut,
    String? timezone,
    TimezoneProvider? timezoneProvider,
  }) : _timezoneProvider =
           timezoneProvider ??
           (timezone != null ? () async => timezone : defaultTimezoneProvider) {
    _setupInterceptors();
  }

  static String? _extractDetail(dynamic data) {
    if (data is Map && data['detail'] != null) {
      final detail = data['detail'];
      if (detail is String) {
        final trimmed = detail.trim();
        return trimmed.isEmpty ? null : trimmed;
      }
      if (detail is List) {
        final messages = detail
            .whereType<Map>()
            .map((item) => item['msg']?.toString().trim())
            .where((msg) => msg != null && msg.isNotEmpty)
            .cast<String>()
            .toList();
        if (messages.isNotEmpty) {
          return messages.join('. ');
        }
        return null;
      }
      return detail.toString();
    }
    return null;
  }

  static ApiException buildApiException(DioException error) {
    if (error.error is ApiException) {
      return error.error as ApiException;
    }
    if (error.type == DioExceptionType.cancel &&
        identical(error.error, _timeoutSentinel)) {
      return const ApiException.timeout();
    }
    if (error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout) {
      return const ApiException.timeout();
    }
    if (error.type == DioExceptionType.connectionError) {
      return const ApiException.offline();
    }
    final response = error.response;
    if (response == null) {
      if (error.type == DioExceptionType.cancel) {
        return ApiException(
          0,
          error.message ?? 'Cancelled',
          kind: ApiErrorKind.unknown,
        );
      }
      return const ApiException.offline();
    }
    final status = response.statusCode ?? 500;
    final detail = _extractDetail(response.data);
    final fallback =
        detail ?? response.statusMessage ?? error.message ?? 'Request failed';
    if (status == 401) {
      return ApiException.unauthorized(detail ?? 'Unauthorized');
    }
    if (status == 400 || status == 422) {
      return ApiException.validation(
        detail ?? 'Please check what you entered and try again.',
        statusCode: status,
      );
    }
    if (status >= 500) {
      return ApiException.server(fallback, status);
    }
    return ApiException(status, fallback, kind: ApiErrorKind.unknown);
  }

  static Duration? _deadlineFor(BaseOptions options, {bool hasBody = false}) {
    final connect = options.connectTimeout ?? Duration.zero;
    final send = hasBody
        ? (options.sendTimeout ?? Duration.zero)
        : Duration.zero;
    final receive = options.receiveTimeout ?? Duration.zero;
    final total = connect + send + receive;
    return total > Duration.zero ? total : null;
  }

  static Future<Response<T>> postWithTimeout<T>(
    Dio targetDio,
    String path, {
    Object? data,
  }) {
    return _runWithDeadline<T>(
      targetDio.options,
      hasBody: data != null,
      call: (cancelToken) =>
          targetDio.post<T>(path, data: data, cancelToken: cancelToken),
    );
  }

  static Future<Response<T>> _runWithDeadline<T>(
    BaseOptions options, {
    required bool hasBody,
    CancelToken? cancelToken,
    Duration? timeout,
    required Future<Response<T>> Function(CancelToken? cancelToken) call,
  }) async {
    final deadline = timeout ?? _deadlineFor(options, hasBody: hasBody);
    if (deadline == null && cancelToken == null) {
      return call(null);
    }
    final effectiveToken = CancelToken();
    void forwardCancel() {
      if (!effectiveToken.isCancelled) {
        effectiveToken.cancel(cancelToken?.cancelError);
      }
    }

    if (cancelToken != null) {
      if (cancelToken.isCancelled) {
        forwardCancel();
      } else {
        unawaited(cancelToken.whenCancel.then((_) => forwardCancel()));
      }
    }
    Timer? timer;
    if (deadline != null) {
      timer = Timer(deadline, () {
        if (!effectiveToken.isCancelled) {
          effectiveToken.cancel(_timeoutSentinel);
        }
      });
    }
    try {
      return await call(effectiveToken);
    } finally {
      timer?.cancel();
    }
  }

  void _setupInterceptors() {
    dio.interceptors.add(
      QueuedInterceptorsWrapper(
        onRequest: (options, handler) async {
          final tokens = await store.read();
          if (tokens != null) {
            options.headers['Authorization'] = 'Bearer ${tokens.access}';
          }
          options.headers['X-Timezone'] = await _resolveTimezone();
          return handler.next(options);
        },
        onError: (DioException error, handler) async {
          final statusCode = error.response?.statusCode;
          if (statusCode == 401 &&
              error.requestOptions.extra['_isRetry'] != true) {
            final authHeader = error.requestOptions.headers['Authorization']
                ?.toString();
            final failedAccessToken =
                (authHeader != null && authHeader.startsWith('Bearer '))
                ? authHeader.substring(7)
                : null;

            if (failedAccessToken == null) {
              // Unauthenticated requests (e.g. /api/auth/signin or /signup) must
              // not trigger sign-out or a session-expired message on 401.
              return handler.reject(_wrapException(error));
            }

            final tokens = await store.read();
            if (tokens == null || tokens.refresh.isEmpty) {
              await _handleSignOut();
              return handler.reject(_wrapException(error));
            }

            try {
              Tokens newTokens;
              if (tokens.access != failedAccessToken) {
                // A concurrent refresh has already updated the token store
                newTokens = tokens;
              } else {
                newTokens = await _performRefresh(tokens.refresh);
              }

              final reqOptions = error.requestOptions;
              reqOptions.extra['_isRetry'] = true;
              reqOptions.headers['Authorization'] =
                  'Bearer ${newTokens.access}';
              reqOptions.headers['X-Timezone'] = await _resolveTimezone();

              try {
                // Retry on a bare Dio so a second 401 never re-enters this queue.
                final retryResponse = await _bareDio.fetch<dynamic>(reqOptions);
                return handler.resolve(retryResponse);
              } on DioException catch (retryError) {
                final retryStatus = retryError.response?.statusCode;
                if (retryStatus == 401) {
                  await _handleSignOut();
                }
                return handler.reject(_wrapException(retryError));
              }
            } catch (refreshError) {
              if (_isTransientRefreshError(refreshError)) {
                return handler.reject(
                  _wrapRefreshError(refreshError, error.requestOptions),
                );
              }
              await _handleSignOut();
              return handler.reject(_wrapException(error));
            }
          }

          return handler.reject(_wrapException(error));
        },
      ),
    );
  }

  bool _isTransientRefreshError(Object error) {
    final ApiException apiEx;
    if (error is ApiException) {
      apiEx = error;
    } else if (error is DioException) {
      apiEx = buildApiException(error);
    } else {
      return false;
    }
    return apiEx.kind == ApiErrorKind.offline ||
        apiEx.kind == ApiErrorKind.timeout ||
        apiEx.kind == ApiErrorKind.server;
  }

  DioException _wrapRefreshError(
    Object refreshError,
    RequestOptions requestOptions,
  ) {
    if (refreshError is DioException) {
      return _wrapException(refreshError);
    }
    final apiEx = refreshError is ApiException
        ? refreshError
        : ApiException(0, refreshError.toString(), kind: ApiErrorKind.unknown);
    return DioException(
      requestOptions: requestOptions,
      error: apiEx,
      message: apiEx.message,
    );
  }

  Future<Tokens> _performRefresh(String refreshToken) async {
    if (_refreshFuture != null) {
      return _refreshFuture!;
    }
    final future = () async {
      final newTokens = await refresh(refreshToken);
      await store.write(newTokens);
      return newTokens;
    }();
    _refreshFuture = future;
    try {
      return await future;
    } finally {
      _refreshFuture = null;
    }
  }

  Future<void> _handleSignOut() async {
    await store.clear();
    onSignedOut();
  }

  DioException _wrapException(DioException error) {
    final apiException = buildApiException(error);
    return DioException(
      requestOptions: error.requestOptions,
      response: error.response,
      type: error.type,
      error: apiException,
      message: apiException.message,
    );
  }

  ApiException _extractApiException(dynamic error) {
    if (error is ApiException) return error;
    if (error is DioException) {
      return buildApiException(error);
    }
    return ApiException(0, error.toString(), kind: ApiErrorKind.unknown);
  }

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    try {
      final res = await _runWithDeadline<dynamic>(
        dio.options,
        hasBody: false,
        call: (cancelToken) => dio.get<dynamic>(
          path,
          queryParameters: query,
          cancelToken: cancelToken,
        ),
      );
      if (res.data is Map<String, dynamic>) {
        return res.data as Map<String, dynamic>;
      } else if (res.data is Map) {
        return Map<String, dynamic>.from(res.data as Map);
      }
      return <String, dynamic>{'data': res.data};
    } catch (e) {
      throw _extractApiException(e);
    }
  }

  Future<Map<String, dynamic>> postJson(
    String path,
    Object? body, {
    CancelToken? cancelToken,
    Duration? timeout,
  }) async {
    try {
      final options = timeout == null
          ? null
          : Options(receiveTimeout: timeout, sendTimeout: timeout);
      final res = await _runWithDeadline<dynamic>(
        dio.options,
        hasBody: body != null,
        cancelToken: cancelToken,
        timeout: timeout,
        call: (effectiveToken) => dio.post<dynamic>(
          path,
          data: body,
          options: options,
          cancelToken: effectiveToken,
        ),
      );
      if (res.data is Map<String, dynamic>) {
        return res.data as Map<String, dynamic>;
      } else if (res.data is Map) {
        return Map<String, dynamic>.from(res.data as Map);
      }
      return <String, dynamic>{'data': res.data};
    } catch (e) {
      throw _extractApiException(e);
    }
  }

  /// Tells the server to end a session that has already been cleared on this
  /// device. Sends [accessToken] by hand on a client without the sign-in queue
  /// or the session-expired handling: the person is already signed out here,
  /// so a 401 from this call must not show "Your session ended".
  Future<void> postSignOut(String accessToken) async {
    try {
      await _runWithDeadline<dynamic>(
        _bareDio.options,
        hasBody: false,
        call: (cancelToken) => _bareDio.post<dynamic>(
          '/api/auth/signout',
          options: Options(headers: {'Authorization': 'Bearer $accessToken'}),
          cancelToken: cancelToken,
        ),
      );
    } catch (e) {
      throw _extractApiException(e);
    }
  }

  Future<Map<String, dynamic>> putJson(String path, Object? body) async {
    try {
      final res = await _runWithDeadline<dynamic>(
        dio.options,
        hasBody: body != null,
        call: (cancelToken) =>
            dio.put<dynamic>(path, data: body, cancelToken: cancelToken),
      );
      if (res.data is Map<String, dynamic>) {
        return res.data as Map<String, dynamic>;
      } else if (res.data is Map) {
        return Map<String, dynamic>.from(res.data as Map);
      }
      return <String, dynamic>{'data': res.data};
    } catch (e) {
      throw _extractApiException(e);
    }
  }

  Future<Map<String, dynamic>> patchJson(String path, Object? body) async {
    try {
      final res = await _runWithDeadline<dynamic>(
        dio.options,
        hasBody: body != null,
        call: (cancelToken) =>
            dio.patch<dynamic>(path, data: body, cancelToken: cancelToken),
      );
      if (res.data is Map<String, dynamic>) {
        return res.data as Map<String, dynamic>;
      } else if (res.data is Map) {
        return Map<String, dynamic>.from(res.data as Map);
      }
      return <String, dynamic>{'data': res.data};
    } catch (e) {
      throw _extractApiException(e);
    }
  }

  Future<void> delete(String path) async {
    try {
      await _runWithDeadline<dynamic>(
        dio.options,
        hasBody: false,
        call: (cancelToken) =>
            dio.delete<dynamic>(path, cancelToken: cancelToken),
      );
    } catch (e) {
      throw _extractApiException(e);
    }
  }

  Future<dynamic> deleteJson(String path) async {
    try {
      final res = await _runWithDeadline<dynamic>(
        dio.options,
        hasBody: false,
        call: (cancelToken) =>
            dio.delete<dynamic>(path, cancelToken: cancelToken),
      );
      return res.data;
    } catch (e) {
      throw _extractApiException(e);
    }
  }
}

final tokenStoreProvider = Provider<TokenStore>((ref) {
  return SecureTokenStore();
});

final timezoneProvider = Provider<TimezoneProvider>((ref) {
  return defaultTimezoneProvider;
});

final apiClientProvider = Provider<ApiClient>((ref) {
  final baseOptions = BaseOptions(
    baseUrl: ApiConfig.baseUrl,
    connectTimeout: ApiClient.connectTimeout,
    sendTimeout: ApiClient.sendTimeout,
    receiveTimeout: ApiClient.receiveTimeout,
  );
  final dio = Dio(baseOptions);
  final refreshDio = Dio(baseOptions)
    ..httpClientAdapter = _DelegatingHttpClientAdapter(
      () => dio.httpClientAdapter,
    );
  final store = ref.watch(tokenStoreProvider);
  final getTimezone = ref.watch(timezoneProvider);
  return ApiClient(
    dio: dio,
    store: store,
    timezoneProvider: getTimezone,
    refresh: (refresh) async {
      final response = await ApiClient.postWithTimeout<Map<String, dynamic>>(
        refreshDio,
        '/api/auth/refresh',
        data: {'refresh_token': refresh},
      );
      final data = response.data!;
      return Tokens(
        access: data['access_token'] as String,
        refresh: data['refresh_token'] as String,
      );
    },
    onSignedOut: () {
      ref
          .read(authControllerProvider.notifier)
          .handleSignedOut(sessionExpired: true);
    },
  );
});
