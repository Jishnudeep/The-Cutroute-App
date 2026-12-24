import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/features/auth/auth_controller.dart';
import 'package:cutroute/features/auth/auth_repository.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/main.dart';
import 'package:cutroute/screens/sign_in_screen.dart';
import 'package:cutroute/screens/today_screen.dart';

class _PendingRestoreAuthRepo implements AuthRepository {
  final Completer<RestoreResult> restoreCompleter;
  final TokenStore _store = InMemoryTokenStore();

  _PendingRestoreAuthRepo(this.restoreCompleter);

  @override
  TokenStore get tokenStore => _store;

  @override
  Future<RestoreResult> restore() => restoreCompleter.future;

  @override
  Future<void> signIn(String email, String password) async {}

  @override
  Future<void> signOut() async {}

  @override
  Future<AuthResult> signUp(String email, String password) async =>
      const ConfirmationRequired(email: 'a@example.com');
}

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
  group('Splash while auth unknown', () {
    testWidgets(
      'while restore() is pending, shows splash spinner and not Get Started; shows Welcome once signedOut',
      (tester) async {
        final completer = Completer<RestoreResult>();
        final repo = _PendingRestoreAuthRepo(completer);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [authRepositoryProvider.overrideWithValue(repo)],
            child: const CutRouteApp(),
          ),
        );
        await tester.pump();
        await tester.pump();

        expect(find.text('Get started'), findsNothing);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.text('CutRoute'), findsOneWidget);

        completer.complete(RestoreResult.signedOut);
        await tester.pumpAndSettle();

        expect(find.text('Get started'), findsOneWidget);
      },
    );

    testWidgets(
      'when restore() returns unreachable, navigates straight to Workouts without flashing Welcome',
      (tester) async {
        final completer = Completer<RestoreResult>();
        final repo = _PendingRestoreAuthRepo(completer);
        final tokenStore = InMemoryTokenStore(
          const Tokens(access: 'acc', refresh: 'ref'),
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(repo),
              tokenStoreProvider.overrideWithValue(tokenStore),
              timezoneProvider.overrideWithValue(() async => 'UTC'),
            ],
            child: const CutRouteApp(),
          ),
        );
        await tester.pump();

        final container = ProviderScope.containerOf(
          tester.element(find.byType(CutRouteApp)),
        );
        // Stub adapter offline so WorkoutsRoutinesScreen does not hit real network.
        container.read(apiClientProvider).dio.httpClientAdapter = _AdapterStub((
          options,
        ) async {
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
          );
        });

        expect(find.text('Get started'), findsNothing);

        completer.complete(RestoreResult.unreachable);
        await tester.pumpAndSettle();

        expect(find.byType(TodayScreen), findsOneWidget);
        expect(find.text('Get started'), findsNothing);
      },
    );
  });

  group('Session expiry and refresh flows', () {
    testWidgets(
      '401 on every endpoint including /api/auth/refresh signs out, clears store, redirects to /signin with message, and clears message on next sign-in attempt',
      (tester) async {
        final tokenStore = InMemoryTokenStore(
          const Tokens(access: 'old-access', refresh: 'dead-refresh'),
        );

        var return401All = false;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              tokenStoreProvider.overrideWithValue(tokenStore),
              timezoneProvider.overrideWithValue(() async => 'UTC'),
            ],
            child: const CutRouteApp(),
          ),
        );

        final container = ProviderScope.containerOf(
          tester.element(find.byType(CutRouteApp)),
        );
        container.read(apiClientProvider).dio.httpClientAdapter = _AdapterStub((
          options,
        ) async {
          if (!return401All && options.path == '/api/profiles/me') {
            return ResponseBody.fromString(
              jsonEncode({'id': 'u1'}),
              200,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          }
          if (!return401All && options.path == '/api/routines') {
            return ResponseBody.fromString(
              jsonEncode({'data': []}),
              200,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          }
          if (!return401All && options.path == '/api/workouts/calendar') {
            return ResponseBody.fromString(
              jsonEncode({'dates': []}),
              200,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          }
          if (!return401All && options.path == '/api/workouts/active') {
            return ResponseBody.fromString(
              jsonEncode({'data': null}),
              200,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          }
          if (!return401All && options.path != '/api/auth/refresh') {
            final body = switch (options.path) {
              '/api/meals/summary' => {
                'date': '2026-12-23',
                'targets': null,
                'consumed': {
                  'calories': 0,
                  'protein_g': 0,
                  'carbs_g': 0,
                  'fat_g': 0,
                  'fiber_g': 0,
                },
                'cardio_adds_to_budget': false,
                'cardio_kcal': 0,
              },
              '/api/weight/latest' => {'data': null},
              '/api/weight/trend' => {
                'points': [],
                'trend_kg': null,
                'latest_weight_kg': null,
                'latest_date': null,
                'stale': false,
                'average_7d_kg': null,
                'weekly_rate_kg': null,
                'changes': [],
                'target_weight_kg': null,
                'to_target_kg': null,
                'target_reached': false,
                'pace': null,
                'projection': {
                  'date': null,
                  'reason': 'no_weigh_ins',
                  'weigh_ins_needed': 2,
                  'days_needed': 7,
                },
              },
              '/api/workouts/recovery' => {'muscles': []},
              _ => {'data': []},
            };
            return ResponseBody.fromString(
              jsonEncode(body),
              200,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          }
          return ResponseBody.fromString(
            jsonEncode({'detail': 'Unauthorized'}),
            401,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        });

        await tester.pumpAndSettle();
        expect(find.byType(TodayScreen), findsOneWidget);
        expect(container.read(authControllerProvider), AuthState.signedIn);

        // Now every endpoint including /api/auth/refresh returns 401.
        return401All = true;
        final listFuture = container.read(routineRepositoryProvider).list();
        // Catch asynchronously so unhandled zone error isn't reported before expectLater.
        Object? caughtError;
        final done = listFuture.then<void>(
          (_) {},
          onError: (Object e) {
            caughtError = e;
          },
        );
        await tester.pumpAndSettle();
        await done;

        expect(
          caughtError,
          isA<ApiException>().having(
            (e) => e.kind,
            'kind',
            ApiErrorKind.unauthorized,
          ),
        );

        expect(await tokenStore.read(), isNull);
        expect(container.read(authControllerProvider), AuthState.signedOut);
        expect(find.byType(SignInScreen), findsOneWidget);
        expect(
          find.text('Your session ended. Please sign in again.'),
          findsOneWidget,
        );

        // Next sign-in attempt clears the sessionExpiredMessage.
        await tester.enterText(
          find.byType(TextField).at(0),
          'user@example.com',
        );
        await tester.enterText(find.byType(TextField).at(1), 'badpass');
        await tester.ensureVisible(find.text('Sign in'));
        await tester.tap(find.text('Sign in'));
        await tester.pumpAndSettle();

        expect(
          find.text('Your session ended. Please sign in again.'),
          findsNothing,
        );
        expect(find.text('Email or password is wrong.'), findsOneWidget);
      },
    );

    test(
      '401 then successful refresh retries and succeeds without signing out',
      () async {
        final tokenStore = InMemoryTokenStore(
          const Tokens(access: 'expired-acc', refresh: 'good-ref'),
        );
        final container = ProviderContainer(
          overrides: [
            tokenStoreProvider.overrideWithValue(tokenStore),
            timezoneProvider.overrideWithValue(() async => 'UTC'),
          ],
        );
        addTearDown(container.dispose);

        final client = container.read(apiClientProvider);
        client.dio.httpClientAdapter = _AdapterStub((options) async {
          if (options.path == '/api/auth/refresh') {
            return ResponseBody.fromString(
              jsonEncode({
                'access_token': 'fresh-acc',
                'refresh_token': 'fresh-ref',
              }),
              200,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          }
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
            jsonEncode({'data': []}),
            200,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        });

        await container.read(authControllerProvider.notifier).restore();
        expect(container.read(authControllerProvider), AuthState.signedIn);

        final routines = await container.read(routineRepositoryProvider).list();
        expect(routines, isEmpty);
        expect(container.read(authControllerProvider), AuthState.signedIn);
        expect((await tokenStore.read())?.access, 'fresh-acc');
      },
    );

    testWidgets(
      'wrong-password 401 on SignInScreen keeps sessionExpiredMessage null and reopening SignIn shows no banner',
      (tester) async {
        final tokenStore = InMemoryTokenStore();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              tokenStoreProvider.overrideWithValue(tokenStore),
              timezoneProvider.overrideWithValue(() async => 'UTC'),
            ],
            child: const CutRouteApp(),
          ),
        );

        final container = ProviderScope.containerOf(
          tester.element(find.byType(CutRouteApp)),
        );
        container.read(apiClientProvider).dio.httpClientAdapter = _AdapterStub((
          options,
        ) async {
          return ResponseBody.fromString(
            jsonEncode({'detail': 'Invalid credentials.'}),
            401,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        });

        await tester.pumpAndSettle();

        // Navigate from WelcomeScreen to SignInScreen.
        await tester.ensureVisible(find.text('Sign in'));
        await tester.tap(find.text('Sign in'));
        await tester.pumpAndSettle();
        expect(find.byType(SignInScreen), findsOneWidget);

        await tester.enterText(
          find.byType(TextField).at(0),
          'user@example.com',
        );
        await tester.enterText(find.byType(TextField).at(1), 'wrongpass');
        await tester.ensureVisible(find.text('Sign in'));
        await tester.tap(find.text('Sign in'));
        await tester.pumpAndSettle();

        expect(find.text('Email or password is wrong.'), findsOneWidget);
        expect(container.read(sessionExpiredMessageProvider), isNull);

        // Leave SignInScreen back to WelcomeScreen and reopen SignInScreen.
        await tester.tap(find.byIcon(Icons.arrow_back));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Sign in'));
        await tester.tap(find.text('Sign in'));
        await tester.pumpAndSettle();

        expect(
          find.text('Your session ended. Please sign in again.'),
          findsNothing,
        );
        expect(container.read(sessionExpiredMessageProvider), isNull);
      },
    );

    testWidgets(
      'leaving expired SignInScreen back to Welcome or via Sign Up clears sessionExpiredMessage',
      (tester) async {
        final tokenStore = InMemoryTokenStore(
          const Tokens(access: 'old-acc', refresh: 'dead-ref'),
        );
        var fail401 = false;

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              tokenStoreProvider.overrideWithValue(tokenStore),
              timezoneProvider.overrideWithValue(() async => 'UTC'),
            ],
            child: const CutRouteApp(),
          ),
        );

        final container = ProviderScope.containerOf(
          tester.element(find.byType(CutRouteApp)),
        );
        container.read(apiClientProvider).dio.httpClientAdapter = _AdapterStub((
          options,
        ) async {
          if (!fail401 && options.path == '/api/profiles/me') {
            return ResponseBody.fromString(
              jsonEncode({'id': 'u1'}),
              200,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          }
          if (!fail401 && options.path == '/api/routines') {
            return ResponseBody.fromString(
              jsonEncode({'data': []}),
              200,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          }
          if (!fail401 && options.path == '/api/workouts/calendar') {
            return ResponseBody.fromString(
              jsonEncode({'dates': []}),
              200,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          }
          if (!fail401 && options.path == '/api/workouts/active') {
            return ResponseBody.fromString(
              jsonEncode({'data': null}),
              200,
              headers: {
                Headers.contentTypeHeader: [Headers.jsonContentType],
              },
            );
          }
          return ResponseBody.fromString(
            jsonEncode({'detail': 'Unauthorized'}),
            401,
            headers: {
              Headers.contentTypeHeader: [Headers.jsonContentType],
            },
          );
        });

        await tester.pumpAndSettle();
        fail401 = true;
        final req = container
            .read(routineRepositoryProvider)
            .list()
            .then<void>((_) {}, onError: (_) {});
        await tester.pumpAndSettle();
        await req;

        expect(find.byType(SignInScreen), findsOneWidget);
        expect(
          find.text('Your session ended. Please sign in again.'),
          findsOneWidget,
        );

        // User goes back to WelcomeScreen by their own action -> clears message.
        await tester.tap(find.byIcon(Icons.arrow_back));
        await tester.pumpAndSettle();
        expect(container.read(sessionExpiredMessageProvider), isNull);

        // Opening SignInScreen again shows no stale session-expired banner.
        await tester.ensureVisible(find.text('Sign in'));
        await tester.tap(find.text('Sign in'));
        await tester.pumpAndSettle();
        expect(
          find.text('Your session ended. Please sign in again.'),
          findsNothing,
        );

        // Also check when expired SignInScreen is left via Sign Up link.
        container
            .read(authControllerProvider.notifier)
            .handleSignedOut(sessionExpired: true);
        await tester.pumpAndSettle();
        expect(
          find.text('Your session ended. Please sign in again.'),
          findsOneWidget,
        );
        final signUpLink = find.textContaining('Sign up', findRichText: true);
        await tester.ensureVisible(signUpLink);
        await tester.tap(signUpLink);
        await tester.pumpAndSettle();
        expect(container.read(sessionExpiredMessageProvider), isNull);
      },
    );
  });
}
