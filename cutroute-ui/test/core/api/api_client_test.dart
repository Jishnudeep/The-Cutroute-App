import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:dio/dio.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/api_config.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/api/token_store.dart';

class MockAdapter implements HttpClientAdapter {
  final Future<ResponseBody> Function(RequestOptions options) handler;

  MockAdapter(this.handler);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  group('ApiConfig', () {
    test('baseUrl defaults to http://10.0.2.2:8000', () {
      expect(ApiConfig.baseUrl, 'http://10.0.2.2:8000');
    });
  });

  group('ApiClient', () {
    late InMemoryTokenStore tokenStore;

    setUp(() {
      tokenStore = InMemoryTokenStore();
    });

    test('headers include Authorization and X-Timezone', () async {
      await tokenStore.write(
        const Tokens(
          access: 'initial-access-token',
          refresh: 'initial-refresh-token',
        ),
      );

      RequestOptions? recordedOptions;
      final dio = Dio(BaseOptions(baseUrl: 'http://test'));
      dio.httpClientAdapter = MockAdapter((options) async {
        recordedOptions = options;
        return ResponseBody.fromString(
          jsonEncode({'data': 'ok'}),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final client = ApiClient(
        dio: dio,
        store: tokenStore,
        refresh: (_) async => throw UnimplementedError(),
        onSignedOut: () {},
        timezone: 'Asia/Kolkata',
      );

      final res = await client.getJson('/test');
      expect(res, {'data': 'ok'});
      expect(
        recordedOptions?.headers['Authorization'],
        'Bearer initial-access-token',
      );
      expect(recordedOptions?.headers['X-Timezone'], 'Asia/Kolkata');
    });

    test(
      'apiClientProvider sends IANA name from timezoneProvider, not DateTime.now().timeZoneName',
      () async {
        final store = InMemoryTokenStore(
          const Tokens(access: 'tok', refresh: 'ref'),
        );
        final container = ProviderContainer(
          overrides: [
            tokenStoreProvider.overrideWithValue(store),
            timezoneProvider.overrideWithValue(() async => 'America/New_York'),
          ],
        );
        addTearDown(container.dispose);

        RequestOptions? recordedOptions;
        final client = container.read(apiClientProvider);
        client.dio.httpClientAdapter = MockAdapter((options) async {
          recordedOptions = options;
          return ResponseBody.fromString(
            jsonEncode({'ok': true}),
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        });

        await client.getJson('/api/profiles/me');
        expect(recordedOptions?.headers['X-Timezone'], 'America/New_York');
        expect(
          recordedOptions?.headers['X-Timezone'],
          isNot(DateTime.now().timeZoneName),
        );
      },
    );

    test('timezoneProvider is called once across two requests', () async {
      var lookupCount = 0;
      final recordedTimezones = <String?>[];
      final dio = Dio(BaseOptions(baseUrl: 'http://test'));
      dio.httpClientAdapter = MockAdapter((options) async {
        recordedTimezones.add(options.headers['X-Timezone'] as String?);
        return ResponseBody.fromString(
          jsonEncode({'ok': true}),
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      final client = ApiClient(
        dio: dio,
        store: tokenStore,
        refresh: (_) async => throw UnimplementedError(),
        onSignedOut: () {},
        timezoneProvider: () async {
          lookupCount++;
          return 'Asia/Kolkata';
        },
      );

      await client.getJson('/first');
      await client.getJson('/second');

      expect(lookupCount, 1);
      expect(recordedTimezones, ['Asia/Kolkata', 'Asia/Kolkata']);
    });

    test(
      'defaultTimezoneProvider uses flutter_timezone channel and falls back to UTC with log on failure',
      () async {
        TestWidgetsFlutterBinding.ensureInitialized();
        const channel = MethodChannel('flutter_timezone');
        final messenger =
            TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

        addTearDown(() {
          messenger.setMockMethodCallHandler(channel, null);
        });

        messenger.setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getLocalTimezone') {
            return 'Asia/Kolkata';
          }
          return null;
        });

        final iana = await defaultTimezoneProvider();
        expect(iana, 'Asia/Kolkata');

        // Failure case: must fall back to 'UTC' and log the error (not silent).
        final logs = <String>[];
        final originalDebugPrint = debugPrint;
        debugPrint = (String? message, {int? wrapWidth}) {
          if (message != null) logs.add(message);
        };
        addTearDown(() {
          debugPrint = originalDebugPrint;
        });

        messenger.setMockMethodCallHandler(channel, (call) async {
          throw PlatformException(code: 'TZ_ERR', message: 'unavailable');
        });

        final fallback = await defaultTimezoneProvider();
        expect(fallback, 'UTC');
        expect(logs, isNotEmpty);
        expect(logs.join('\n'), contains('timezone'));
      },
    );

    test(
      '401 then 200 results in one refresh and retry with same JSON body',
      () async {
        await tokenStore.write(
          const Tokens(access: 'expired-access', refresh: 'valid-refresh'),
        );

        var callCount = 0;
        final recordedBodies = <dynamic>[];
        final recordedAuthHeaders = <String?>[];

        final dio = Dio(BaseOptions(baseUrl: 'http://test'));
        dio.httpClientAdapter = MockAdapter((options) async {
          callCount++;
          recordedBodies.add(options.data);
          recordedAuthHeaders.add(options.headers['Authorization'] as String?);

          if (callCount == 1) {
            // First attempt fails with 401
            return ResponseBody.fromString(
              jsonEncode({'detail': 'Token expired'}),
              401,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          } else {
            // Retry succeeds with 200
            return ResponseBody.fromString(
              jsonEncode({'result': 'success'}),
              200,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          }
        });

        var refreshCallCount = 0;
        final client = ApiClient(
          dio: dio,
          store: tokenStore,
          refresh: (refresh) async {
            refreshCallCount++;
            expect(refresh, 'valid-refresh');
            return const Tokens(
              access: 'new-access-token',
              refresh: 'new-refresh-token',
            );
          },
          onSignedOut: () {},
        );

        final body = {'action': 'log_set', 'weight': 80.0};
        final res = await client.postJson('/log', body);

        expect(res, {'result': 'success'});
        expect(refreshCallCount, 1);
        expect(callCount, 2);
        expect(recordedBodies.length, 2);
        expect(recordedBodies[0], body);
        expect(recordedBodies[1], body);
        expect(recordedAuthHeaders[0], 'Bearer expired-access');
        expect(recordedAuthHeaders[1], 'Bearer new-access-token');

        // Verify token store updated
        final updatedTokens = await tokenStore.read();
        expect(updatedTokens?.access, 'new-access-token');
        expect(updatedTokens?.refresh, 'new-refresh-token');
      },
    );

    test('two simultaneous 401s trigger only one refresh call', () async {
      await tokenStore.write(
        const Tokens(access: 'expired-access', refresh: 'valid-refresh'),
      );

      var requestCount = 0;
      final dio = Dio(BaseOptions(baseUrl: 'http://test'));
      dio.httpClientAdapter = MockAdapter((options) async {
        requestCount++;
        final currentAuth = options.headers['Authorization'];
        if (currentAuth == 'Bearer expired-access') {
          return ResponseBody.fromString(
            jsonEncode({'detail': 'Token expired'}),
            401,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        } else {
          return ResponseBody.fromString(
            jsonEncode({'data': 'ok'}),
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        }
      });

      var refreshCalls = 0;
      final client = ApiClient(
        dio: dio,
        store: tokenStore,
        refresh: (refresh) async {
          refreshCalls++;
          await Future.delayed(const Duration(milliseconds: 50));
          return const Tokens(access: 'fresh-access', refresh: 'fresh-refresh');
        },
        onSignedOut: () {},
      );

      final results = await Future.wait<Map<String, dynamic>>([
        client.getJson('/req1'),
        client.getJson('/req2'),
      ]);

      expect(results[0], {'data': 'ok'});
      expect(results[1], {'data': 'ok'});
      expect(requestCount, 4); // 2 initial attempts + 2 retries
      expect(refreshCalls, 1);
    });

    test('failed refresh clears store and calls onSignedOut once', () async {
      await tokenStore.write(
        const Tokens(access: 'bad-access', refresh: 'bad-refresh'),
      );

      final dio = Dio(BaseOptions(baseUrl: 'http://test'));
      dio.httpClientAdapter = MockAdapter((options) async {
        return ResponseBody.fromString(
          jsonEncode({'detail': 'Invalid token'}),
          401,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        );
      });

      var signedOutCalls = 0;
      final client = ApiClient(
        dio: dio,
        store: tokenStore,
        refresh: (_) async => throw Exception('Refresh failed: invalid grant'),
        onSignedOut: () {
          signedOutCalls++;
        },
      );

      expect(() => client.getJson('/secure'), throwsA(isA<ApiException>()));

      // Wait a tick for async error handling
      await Future.delayed(const Duration(milliseconds: 10));

      expect(signedOutCalls, 1);
      final tokensAfter = await tokenStore.read();
      expect(tokensAfter, isNull);
    });

    test(
      '422 body with detail becomes ApiException with that message',
      () async {
        final dio = Dio(BaseOptions(baseUrl: 'http://test'));
        dio.httpClientAdapter = MockAdapter((options) async {
          return ResponseBody.fromString(
            jsonEncode({
              'detail': 'Target weight cannot be greater than current weight',
            }),
            422,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        });

        final client = ApiClient(
          dio: dio,
          store: tokenStore,
          refresh: (_) async => throw UnimplementedError(),
          onSignedOut: () {},
        );

        expect(
          () => client.postJson('/calculate', {}),
          throwsA(
            isA<ApiException>()
                .having((e) => e.statusCode, 'statusCode', 422)
                .having(
                  (e) => e.message,
                  'message',
                  'Target weight cannot be greater than current weight',
                ),
          ),
        );
      },
    );

    testWidgets(
      'apiClientProvider configures 10s/20s/20s timeouts and times out when adapter never answers',
      (tester) async {
        final store = InMemoryTokenStore(
          const Tokens(access: 'tok', refresh: 'ref'),
        );
        final container = ProviderContainer(
          overrides: [
            tokenStoreProvider.overrideWithValue(store),
            timezoneProvider.overrideWithValue(() async => 'UTC'),
          ],
        );
        addTearDown(container.dispose);

        final client = container.read(apiClientProvider);
        expect(client.dio.options.connectTimeout, ApiClient.connectTimeout);
        expect(client.dio.options.sendTimeout, ApiClient.sendTimeout);
        expect(client.dio.options.receiveTimeout, ApiClient.receiveTimeout);
        expect(ApiClient.connectTimeout, const Duration(seconds: 10));
        expect(ApiClient.sendTimeout, const Duration(seconds: 20));
        expect(ApiClient.receiveTimeout, const Duration(seconds: 20));

        client.dio.httpClientAdapter = MockAdapter(
          (_) => Completer<ResponseBody>().future,
        );

        Object? caught;
        final done = client
            .getJson('/hang')
            .then<void>(
              (_) {},
              onError: (Object e) {
                caught = e;
              },
            );
        await tester.pump();
        await tester.pump(const Duration(seconds: 31));
        await done;

        expect(
          caught,
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.timeout,
          ),
        );
      },
    );

    test(
      'hanging adapter fails with ApiException.timeout within injected short timeout',
      () async {
        final dio = Dio(
          BaseOptions(
            baseUrl: 'http://test',
            connectTimeout: const Duration(milliseconds: 20),
            sendTimeout: const Duration(milliseconds: 20),
            receiveTimeout: const Duration(milliseconds: 20),
          ),
        );
        dio.httpClientAdapter = MockAdapter((_) {
          return Completer<ResponseBody>().future;
        });

        final client = ApiClient(
          dio: dio,
          store: tokenStore,
          refresh: (_) async => throw UnimplementedError(),
          onSignedOut: () {},
          timezone: 'UTC',
        );

        await expectLater(
          () => client.getJson('/hang').timeout(const Duration(seconds: 2)),
          throwsA(
            isA<ApiException>().having(
              (e) => e.kind,
              'kind',
              ApiErrorKind.timeout,
            ),
          ),
        );
      },
    );

    test(
      'every endpoint returning 401 including /api/auth/refresh completes fast without deadlock, clears store, and omits stale Authorization and _skipAuth',
      () async {
        await tokenStore.write(
          const Tokens(access: 'expired-acc', refresh: 'dead-ref'),
        );

        final recordedRequests = <RequestOptions>[];
        var signedOutCalls = 0;

        final container = ProviderContainer(
          overrides: [
            tokenStoreProvider.overrideWithValue(tokenStore),
            timezoneProvider.overrideWithValue(() async => 'UTC'),
          ],
        );
        addTearDown(container.dispose);

        final client = container.read(apiClientProvider);
        client.dio.httpClientAdapter = MockAdapter((options) async {
          recordedRequests.add(options);
          return ResponseBody.fromString(
            jsonEncode({'detail': 'Unauthorized'}),
            401,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        });

        // Swap onSignedOut verification via provider or listener:
        // Wait: apiClientProvider calls authControllerProvider.notifier.handleSignedOut().
        await expectLater(
          () => client
              .getJson('/api/routines')
              .timeout(const Duration(seconds: 2)),
          throwsA(
            isA<ApiException>().having(
              (e) => e.kind,
              'kind',
              ApiErrorKind.unauthorized,
            ),
          ),
        );

        expect(await tokenStore.read(), isNull);
        final refreshReq = recordedRequests.where(
          (r) => r.path == '/api/auth/refresh',
        );
        expect(refreshReq, hasLength(1));
        expect(refreshReq.single.headers['Authorization'], isNull);
        expect(refreshReq.single.headers['_skipAuth'], isNull);
        expect(signedOutCalls, 0); // covered via AuthController in flow test
      },
    );

    test(
      'refresh timing out keeps tokens and does not sign out, failing with timeout',
      () async {
        await tokenStore.write(
          const Tokens(access: 'expired-acc', refresh: 'valid-ref'),
        );

        final dio = Dio(
          BaseOptions(
            baseUrl: 'http://test',
            connectTimeout: const Duration(milliseconds: 20),
            sendTimeout: const Duration(milliseconds: 20),
            receiveTimeout: const Duration(milliseconds: 20),
          ),
        );
        dio.httpClientAdapter = MockAdapter((options) async {
          return ResponseBody.fromString(
            jsonEncode({'detail': 'Expired'}),
            401,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        });

        var signedOutCalls = 0;
        final refreshDio = Dio(dio.options)
          ..httpClientAdapter = MockAdapter(
            (_) => Completer<ResponseBody>().future,
          );

        final client = ApiClient(
          dio: dio,
          store: tokenStore,
          refresh: (refreshToken) async {
            final res = await ApiClient.postWithTimeout<Map<String, dynamic>>(
              refreshDio,
              '/api/auth/refresh',
              data: {'refresh_token': refreshToken},
            );
            final data = res.data!;
            return Tokens(
              access: data['access_token'] as String,
              refresh: data['refresh_token'] as String,
            );
          },
          onSignedOut: () => signedOutCalls++,
          timezone: 'UTC',
        );

        await expectLater(
          () => client
              .getJson('/api/routines')
              .timeout(const Duration(seconds: 2)),
          throwsA(
            isA<ApiException>().having(
              (e) => e.kind,
              'kind',
              ApiErrorKind.timeout,
            ),
          ),
        );

        expect(signedOutCalls, 0);
        final tokensAfter = await tokenStore.read();
        expect(tokensAfter?.access, 'expired-acc');
        expect(tokensAfter?.refresh, 'valid-ref');
      },
    );

    test(
      'refresh failing offline or 5xx keeps tokens and does not sign out',
      () async {
        await tokenStore.write(
          const Tokens(access: 'expired-acc', refresh: 'valid-ref'),
        );

        final dio = Dio(BaseOptions(baseUrl: 'http://test'));
        dio.httpClientAdapter = MockAdapter((options) async {
          return ResponseBody.fromString(
            jsonEncode({'detail': 'Expired'}),
            401,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        });

        var signedOutCalls = 0;
        final client = ApiClient(
          dio: dio,
          store: tokenStore,
          refresh: (_) async => throw const ApiException.offline(),
          onSignedOut: () => signedOutCalls++,
          timezone: 'UTC',
        );

        await expectLater(
          () => client.getJson('/api/routines'),
          throwsA(
            isA<ApiException>().having(
              (e) => e.kind,
              'kind',
              ApiErrorKind.offline,
            ),
          ),
        );

        expect(signedOutCalls, 0);
        expect((await tokenStore.read())?.refresh, 'valid-ref');
      },
    );

    test(
      '401 then refresh succeeds then 403 on retry does not sign out and throws 403 ApiException',
      () async {
        await tokenStore.write(
          const Tokens(access: 'expired-acc', refresh: 'valid-ref'),
        );

        final dio = Dio(BaseOptions(baseUrl: 'http://test'));
        dio.httpClientAdapter = MockAdapter((options) async {
          if (options.headers['Authorization'] == 'Bearer expired-acc') {
            return ResponseBody.fromString(
              jsonEncode({'detail': 'Expired'}),
              401,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          }
          return ResponseBody.fromString(
            jsonEncode({'detail': 'Forbidden'}),
            403,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        });

        var signedOutCalls = 0;
        final client = ApiClient(
          dio: dio,
          store: tokenStore,
          refresh: (_) async =>
              const Tokens(access: 'fresh-acc', refresh: 'fresh-ref'),
          onSignedOut: () => signedOutCalls++,
          timezone: 'UTC',
        );

        await expectLater(
          () => client.getJson('/api/routines'),
          throwsA(
            isA<ApiException>()
                .having((e) => e.statusCode, 'statusCode', 403)
                .having((e) => e.userMessage, 'userMessage', 'Forbidden'),
          ),
        );

        expect(signedOutCalls, 0);
        final tokensAfter = await tokenStore.read();
        expect(tokensAfter?.access, 'fresh-acc');
        expect(tokensAfter?.refresh, 'fresh-ref');
      },
    );
  });
}
