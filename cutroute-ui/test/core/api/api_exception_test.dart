import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/api/token_store.dart';

class _AdapterStub implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  _AdapterStub(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) => handler(options);

  @override
  void close({bool force = false}) {}
}

void main() {
  group('ApiException kinds and userMessage', () {
    final cases =
        <
          ({
            String name,
            ApiException exception,
            ApiErrorKind expectedKind,
            String expectedMessage,
          })
        >[
          (
            name: 'offline constructor',
            exception: const ApiException.offline(),
            expectedKind: ApiErrorKind.offline,
            expectedMessage:
                'No connection. Check your internet and try again.',
          ),
          (
            name: 'timeout constructor',
            exception: const ApiException.timeout(),
            expectedKind: ApiErrorKind.timeout,
            expectedMessage:
                'That took too long. Check your connection and try again.',
          ),
          (
            name: 'unauthorized constructor',
            exception: const ApiException.unauthorized(),
            expectedKind: ApiErrorKind.unauthorized,
            expectedMessage: 'Your session ended. Please sign in again.',
          ),
          (
            name: 'validation constructor',
            exception: const ApiException.validation(
              'Weight must be positive. Reps must be at most 100',
            ),
            expectedKind: ApiErrorKind.validation,
            expectedMessage:
                'Weight must be positive. Reps must be at most 100',
          ),
          (
            name: 'server 500 constructor',
            exception: const ApiException.server('Database crashed', 500),
            expectedKind: ApiErrorKind.server,
            expectedMessage:
                'Something went wrong on our side. Please try again in a moment.',
          ),
          (
            name: 'unknown constructor',
            exception: const ApiException(0, 'Weird error'),
            expectedKind: ApiErrorKind.unknown,
            expectedMessage: 'Something went wrong. Please try again.',
          ),
          (
            name: '409 conflict preserves server message',
            exception: const ApiException(409, 'Rating already submitted'),
            expectedKind: ApiErrorKind.unknown,
            expectedMessage: 'Rating already submitted',
          ),
        ];

    for (final c in cases) {
      test(c.name, () {
        expect(c.exception.kind, c.expectedKind);
        expect(c.exception.userMessage, c.expectedMessage);
        expect(userMessageFor(c.exception), c.expectedMessage);
      });
    }

    test('userMessageFor returns plain unknown text for non-ApiException', () {
      expect(
        userMessageFor(StateError('raw internal state error')),
        'Something went wrong. Please try again.',
      );
    });
  });

  group('ApiClient DioException mapping', () {
    late InMemoryTokenStore store;

    setUp(() {
      store = InMemoryTokenStore();
    });

    ApiClient buildClientWithError(DioException Function(RequestOptions) make) {
      final dio = Dio(BaseOptions(baseUrl: 'http://test'));
      dio.httpClientAdapter = _AdapterStub((options) async {
        throw make(options);
      });
      return ApiClient(
        dio: dio,
        store: store,
        refresh: (_) async => throw UnimplementedError(),
        onSignedOut: () {},
        timezone: 'UTC',
      );
    }

    test('maps connectionError to offline', () async {
      final client = buildClientWithError(
        (options) => DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
          message:
              'The connection errored: XMLHttpRequest onError callback was called',
        ),
      );

      await expectLater(
        () => client.getJson('/test'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.kind, 'kind', ApiErrorKind.offline)
              .having(
                (e) => e.userMessage,
                'userMessage',
                'No connection. Check your internet and try again.',
              ),
        ),
      );
    });

    for (final timeoutType in [
      DioExceptionType.connectionTimeout,
      DioExceptionType.sendTimeout,
      DioExceptionType.receiveTimeout,
    ]) {
      test('maps $timeoutType to timeout', () async {
        final client = buildClientWithError(
          (options) => DioException(
            requestOptions: options,
            type: timeoutType,
            message: 'Timed out',
          ),
        );

        await expectLater(
          () => client.getJson('/test'),
          throwsA(
            isA<ApiException>()
                .having((e) => e.kind, 'kind', ApiErrorKind.timeout)
                .having(
                  (e) => e.userMessage,
                  'userMessage',
                  'That took too long. Check your connection and try again.',
                ),
          ),
        );
      });
    }

    test('maps missing response on unknown DioException to offline', () async {
      final client = buildClientWithError(
        (options) => DioException(
          requestOptions: options,
          type: DioExceptionType.unknown,
          message: 'SocketException: Connection refused',
        ),
      );

      await expectLater(
        () => client.getJson('/test'),
        throwsA(
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.offline,
          ),
        ),
      );
    });

    test('parses FastAPI 422 detail list into joined msg values', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://test'));
      dio.httpClientAdapter = _AdapterStub((options) async {
        return ResponseBody.fromString(
          jsonEncode({
            'detail': [
              {
                'type': 'less_than_equal',
                'loc': ['body', 'reps'],
                'msg': 'Input should be less than or equal to 100',
                'input': 200,
              },
              {
                'type': 'missing',
                'loc': ['body', 'weight_kg'],
                'msg': 'Field required',
              },
            ],
          }),
          422,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });
      final client = ApiClient(
        dio: dio,
        store: store,
        refresh: (_) async => throw UnimplementedError(),
        onSignedOut: () {},
        timezone: 'UTC',
      );

      await expectLater(
        () => client.postJson('/api/routines', {}),
        throwsA(
          isA<ApiException>()
              .having((e) => e.kind, 'kind', ApiErrorKind.validation)
              .having((e) => e.userMessage, 'userMessage', isNot(contains('{')))
              .having(
                (e) => e.userMessage,
                'userMessage',
                'Input should be less than or equal to 100. Field required',
              ),
        ),
      );
    });

    test('maps 503 response to server kind and plain message', () async {
      final dio = Dio(BaseOptions(baseUrl: 'http://test'));
      dio.httpClientAdapter = _AdapterStub((options) async {
        return ResponseBody.fromString(
          jsonEncode({'detail': 'upstream gateway failure'}),
          503,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });
      final client = ApiClient(
        dio: dio,
        store: store,
        refresh: (_) async => throw UnimplementedError(),
        onSignedOut: () {},
        timezone: 'UTC',
      );

      await expectLater(
        () => client.getJson('/test'),
        throwsA(
          isA<ApiException>()
              .having((e) => e.kind, 'kind', ApiErrorKind.server)
              .having(
                (e) => e.userMessage,
                'userMessage',
                'Something went wrong on our side. Please try again in a moment.',
              ),
        ),
      );
    });
  });
}
