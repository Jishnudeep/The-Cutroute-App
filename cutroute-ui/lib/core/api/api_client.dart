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

class ApiClient {
  final Dio dio;
  final TokenStore store;
  final Future<Tokens> Function(String refresh) refresh;
  final void Function() onSignedOut;
  final TimezoneProvider _timezoneProvider;

  Future<Tokens>? _refreshFuture;
  Future<String>? _timezoneFuture;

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

            final tokens = await store.read();
            if (tokens == null || tokens.refresh.isEmpty) {
              await _handleSignOut();
              return handler.reject(_wrapException(error));
            }

            try {
              Tokens newTokens;
              if (failedAccessToken != null &&
                  tokens.access != failedAccessToken) {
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

              final retryResponse = await dio.fetch<dynamic>(reqOptions);
              return handler.resolve(retryResponse);
            } catch (_) {
              await _handleSignOut();
              return handler.reject(_wrapException(error));
            }
          }

          return handler.reject(_wrapException(error));
        },
      ),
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
    final status = error.response?.statusCode ?? 500;
    String message = error.message ?? 'Unknown error';
    final data = error.response?.data;
    if (data is Map && data['detail'] != null) {
      message = data['detail'].toString();
    } else if (error.response?.statusMessage != null) {
      message = error.response!.statusMessage!;
    }
    return DioException(
      requestOptions: error.requestOptions,
      response: error.response,
      type: error.type,
      error: ApiException(status, message),
      message: message,
    );
  }

  ApiException _extractApiException(dynamic error) {
    if (error is ApiException) return error;
    if (error is DioException) {
      if (error.error is ApiException) {
        return error.error as ApiException;
      }
      final status = error.response?.statusCode ?? 500;
      final data = error.response?.data;
      String message = error.message ?? 'Network error';
      if (data is Map && data['detail'] != null) {
        message = data['detail'].toString();
      }
      return ApiException(status, message);
    }
    return ApiException(500, error.toString());
  }

  Future<Map<String, dynamic>> getJson(
    String path, {
    Map<String, dynamic>? query,
  }) async {
    try {
      final res = await dio.get<dynamic>(path, queryParameters: query);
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

  Future<Map<String, dynamic>> postJson(String path, Object? body) async {
    try {
      final res = await dio.post<dynamic>(path, data: body);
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

  Future<Map<String, dynamic>> putJson(String path, Object? body) async {
    try {
      final res = await dio.put<dynamic>(path, data: body);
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
      await dio.delete<dynamic>(path);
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
  final dio = Dio(BaseOptions(baseUrl: ApiConfig.baseUrl));
  final store = ref.watch(tokenStoreProvider);
  final getTimezone = ref.watch(timezoneProvider);
  return ApiClient(
    dio: dio,
    store: store,
    timezoneProvider: getTimezone,
    refresh: (refresh) async {
      final response = await dio.post<Map<String, dynamic>>(
        '/api/auth/refresh',
        data: {'refresh_token': refresh},
        options: Options(headers: {'_skipAuth': true}),
      );
      final data = response.data!;
      return Tokens(
        access: data['access_token'] as String,
        refresh: data['refresh_token'] as String,
      );
    },
    onSignedOut: () {
      ref.read(authControllerProvider.notifier).handleSignedOut();
    },
  );
});
