import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/core/utils/consent_store.dart';
import 'package:cutroute/features/auth/user_state_reset.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/workouts/active_workout_controller.dart';
import 'package:cutroute/features/workouts/rest_alert.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import '../../test_utils/fake_lift_repository.dart';

const _notifChannel = MethodChannel(
  'dexterous.com/flutter/local_notifications',
);
const _vibrationChannel = MethodChannel('vibration');
const _expectedPattern = [0, 500, 200, 500, 200, 800];

class _RecordedCall {
  final String method;
  final dynamic arguments;
  const _RecordedCall(this.method, this.arguments);
}

class _ThrowingConsentStore implements ConsentStore {
  @override
  Future<bool> hasAccepted() async => throw StateError('read failed');

  @override
  Future<void> markAccepted() async => throw StateError('write failed');

  @override
  Future<void> clear() async => throw StateError('clear failed');
}

class _MockWorkoutRepo extends Mock implements WorkoutRepository {}

class _FakeLoggedSet extends Fake implements LoggedSet {}

Future<void> _flushAsync({int turns = 25}) async {
  for (var i = 0; i < turns; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() => registerFallbackValue(_FakeLoggedSet()));

  late List<_RecordedCall> recorded;
  late List<_RecordedCall> vibrations;
  late Future<dynamic> Function(MethodCall call) notifHandler;
  late Future<dynamic> Function(MethodCall call) vibrationHandler;

  setUp(() {
    recorded = [];
    vibrations = [];
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    notifHandler = (call) async {
      switch (call.method) {
        case 'initialize':
        case 'areNotificationsEnabled':
        case 'canScheduleExactNotifications':
        case 'requestNotificationsPermission':
        case 'openAppNotificationSettings':
          return true;
        default:
          return null;
      }
    };
    vibrationHandler = (call) async => null;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_notifChannel, (call) async {
          recorded.add(_RecordedCall(call.method, call.arguments));
          return notifHandler(call);
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_vibrationChannel, (call) async {
          vibrations.add(_RecordedCall(call.method, call.arguments));
          return vibrationHandler(call);
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_notifChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_vibrationChannel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  LocalNotificationRestAlert makeAlert({
    DateTime Function()? now,
    ConsentStore? askedStore,
    ConsentStore? dismissedStore,
    AppLifecycleState? Function()? lifecycleState,
  }) {
    return LocalNotificationRestAlert(
      now: now,
      askedStore: askedStore ?? InMemoryConsentStore(accepted: true),
      dismissedStore: dismissedStore ?? InMemoryConsentStore(accepted: false),
      lifecycleState: lifecycleState ?? () => AppLifecycleState.resumed,
    );
  }

  group('restAlertProvider', () {
    test('returns NoRestAlert on desktop platforms', () {
      for (final platform in [
        TargetPlatform.windows,
        TargetPlatform.linux,
        TargetPlatform.macOS,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final alert = container.read(restAlertProvider);
        expect(alert, isA<NoRestAlert>());
        expect(alert.shouldShowPermissionHint.value, isFalse);
      }
      expect(recorded, isEmpty);
      expect(vibrations, isEmpty);
    });

    test(
      'returns real alert on Android and iOS without initializing or asking at read time',
      () {
        for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
          debugDefaultTargetPlatformOverride = platform;
          final container = ProviderContainer(
            overrides: [
              restAlertPermissionAskedStoreProvider.overrideWithValue(
                InMemoryConsentStore(),
              ),
              restAlertHintDismissedStoreProvider.overrideWithValue(
                InMemoryConsentStore(),
              ),
            ],
          );
          addTearDown(container.dispose);
          final alert = container.read(restAlertProvider);
          expect(alert, isNot(isA<NoRestAlert>()));
          expect(alert.shouldShowPermissionHint.value, isFalse);
        }
        expect(recorded, isEmpty);
        expect(vibrations, isEmpty);
      },
    );

    test(
      'sign out does not reset permission asked or hint dismissed stores',
      () async {
        final askedStore = InMemoryConsentStore(accepted: true);
        final dismissedStore = InMemoryConsentStore(accepted: true);
        final container = ProviderContainer(
          overrides: [
            restAlertPermissionAskedStoreProvider.overrideWithValue(askedStore),
            restAlertHintDismissedStoreProvider.overrideWithValue(
              dismissedStore,
            ),
          ],
        );
        addTearDown(container.dispose);

        container.read(
          Provider<void>((ref) {
            resetUserScopedProviders(ref);
          }),
        );
        await _flushAsync();

        expect(await askedStore.hasAccepted(), isTrue);
        expect(await dismissedStore.hasAccepted(), isTrue);
      },
    );
  });

  group('LocalNotificationRestAlert (Android)', () {
    test(
      'schedule cancels fixed id then schedules exact UTC alarmClock with expected details',
      () async {
        final now = DateTime.now().toUtc();
        final endsAt = now.add(const Duration(seconds: 60));
        final alert = makeAlert(now: () => now);
        addTearDown(alert.dispose);

        alert.schedule(endsAt);
        await _flushAsync();

        expect(recorded.map((c) => c.method).toList(), [
          'initialize',
          'cancel',
          'canScheduleExactNotifications',
          'zonedSchedule',
        ]);

        final initArgs = Map<String, dynamic>.from(
          recorded[0].arguments as Map,
        );
        expect(initArgs['defaultIcon'], 'ic_rest_timer');

        final cancelArgs = Map<String, dynamic>.from(
          recorded[1].arguments as Map,
        );
        final schedArgs = Map<String, dynamic>.from(
          recorded[3].arguments as Map,
        );
        expect(cancelArgs['id'], schedArgs['id']);
        expect(schedArgs['title'], 'Rest done');
        expect(schedArgs['body'], 'Back to your workout.');
        expect(schedArgs['timeZoneName'], 'Etc/UTC');
        expect(
          DateTime.parse(
            schedArgs['scheduledDateTimeISO8601'] as String,
          ).toUtc().millisecondsSinceEpoch,
          endsAt.millisecondsSinceEpoch,
        );

        final specifics = Map<String, dynamic>.from(
          schedArgs['platformSpecifics'] as Map,
        );
        expect(specifics['scheduleMode'], 'alarmClock');
        expect(specifics['channelId'], 'rest_timer_v1');
        expect(specifics['channelName'], 'Rest timer');
        expect((specifics['channelDescription'] as String).trim(), isNotEmpty);
        expect(specifics['icon'], 'ic_rest_timer');
        expect(specifics['importance'], Importance.max.value);
        expect(specifics['priority'], Priority.max.value);
        expect(specifics['playSound'], isTrue);
        expect(specifics['sound'], 'rest_done');
        expect(specifics['soundSource'], 0);
        expect(specifics['enableVibration'], isTrue);
        expect(
          specifics['vibrationPattern'],
          Int64List.fromList(_expectedPattern),
        );
        expect(
          specifics['audioAttributesUsage'],
          AudioAttributesUsage.notification.value,
        );
        expect(specifics['category'], AndroidNotificationCategory.alarm.name);
        expect(specifics['visibility'], NotificationVisibility.public.index);
        expect(specifics['fullScreenIntent'], isFalse);
        expect(specifics['additionalFlags'], isNull);
        expect(vibrations, isEmpty);
      },
    );

    test(
      'alertNow cancels pending alarm then shows immediately with same id and details and does not vibrate',
      () async {
        final now = DateTime.now().toUtc();
        final alert = makeAlert(now: () => now);
        addTearDown(alert.dispose);

        alert.schedule(now.add(const Duration(seconds: 60)));
        await _flushAsync();
        final schedId = (recorded.last.arguments as Map)['id'];
        final schedSpecifics = Map<String, dynamic>.from(
          (recorded.last.arguments as Map)['platformSpecifics'] as Map,
        )..remove('scheduleMode');

        recorded.clear();
        alert.alertNow();
        await _flushAsync();

        expect(recorded.map((c) => c.method).toList(), [
          'cancel',
          'areNotificationsEnabled',
          'show',
        ]);
        final cancelArgs = Map<String, dynamic>.from(
          recorded[0].arguments as Map,
        );
        final showArgs = Map<String, dynamic>.from(
          recorded[2].arguments as Map,
        );
        expect(cancelArgs['id'], schedId);
        expect(showArgs['id'], schedId);
        expect(showArgs['title'], 'Rest done');
        expect(showArgs['body'], 'Back to your workout.');

        final showSpecifics = Map<String, dynamic>.from(
          showArgs['platformSpecifics'] as Map,
        );
        expect(showSpecifics, schedSpecifics);
        expect(vibrations, isEmpty);
      },
    );

    test(
      'countdownFinished with permission and exact alarm cancels nothing, shows nothing, and does not vibrate',
      () async {
        final now = DateTime.now().toUtc();
        final endsAt = now.add(const Duration(seconds: 60));
        final alert = makeAlert(now: () => endsAt);
        addTearDown(alert.dispose);

        alert.schedule(endsAt);
        await _flushAsync();
        recorded.clear();

        alert.countdownFinished(endsAt);
        await _flushAsync();

        expect(
          recorded.where((c) => c.method == 'cancel' || c.method == 'show'),
          isEmpty,
        );
        expect(vibrations, isEmpty);
      },
    );

    test(
      'schedule with past or present end time shows immediately instead of zonedSchedule',
      () async {
        final now = DateTime.now().toUtc();
        final alert = makeAlert(now: () => now);
        addTearDown(alert.dispose);

        alert.schedule(now.subtract(const Duration(seconds: 1)));
        await _flushAsync();

        expect(recorded.map((c) => c.method).toList(), [
          'initialize',
          'cancel',
          'areNotificationsEnabled',
          'show',
        ]);
        final showArgs = Map<String, dynamic>.from(
          recorded[3].arguments as Map,
        );
        expect(showArgs['title'], 'Rest done');
        expect(showArgs['body'], 'Back to your workout.');

        recorded.clear();
        alert.schedule(now);
        await _flushAsync();

        expect(recorded.map((c) => c.method).toList(), [
          'cancel',
          'areNotificationsEnabled',
          'show',
        ]);
      },
    );

    test('cancel cancels the fixed notification id', () async {
      final now = DateTime.now().toUtc();
      final alert = makeAlert(now: () => now);
      addTearDown(alert.dispose);

      alert.cancel();
      await _flushAsync();

      expect(recorded.map((c) => c.method).toList(), ['initialize', 'cancel']);
      final cancelArgs = Map<String, dynamic>.from(
        recorded[1].arguments as Map,
      );
      expect(cancelArgs['id'], LocalNotificationRestAlert.notificationId);
    });

    test(
      'rapid start, add, add, stop on slow channel leaves nothing pending',
      () async {
        final now = DateTime.now().toUtc();
        final cancelGate = Completer<void>();
        final pending = <int, String>{};
        var cancelCalls = 0;

        notifHandler = (call) async {
          switch (call.method) {
            case 'initialize':
            case 'areNotificationsEnabled':
            case 'canScheduleExactNotifications':
              return true;
            case 'cancel':
              cancelCalls++;
              final id = (call.arguments as Map)['id'] as int;
              if (cancelCalls == 1) {
                await cancelGate.future;
              }
              pending.remove(id);
              return null;
            case 'zonedSchedule':
              final args = call.arguments as Map;
              pending[args['id'] as int] =
                  args['scheduledDateTimeISO8601'] as String;
              return null;
            default:
              return null;
          }
        };

        final alert = makeAlert(now: () => now);
        addTearDown(alert.dispose);
        alert.schedule(now.add(const Duration(seconds: 60)));
        await _flushAsync();

        alert.schedule(now.add(const Duration(seconds: 75)));
        alert.schedule(now.add(const Duration(seconds: 90)));
        alert.cancel();

        cancelGate.complete();
        await _flushAsync();

        expect(pending, isEmpty);
        expect(recorded.where((c) => c.method == 'zonedSchedule'), isEmpty);
        expect(recorded.last.method, 'cancel');
      },
    );

    test(
      'rapid start, stop, start on slow channel leaves only the last schedule pending',
      () async {
        final now = DateTime.now().toUtc();
        final firstCancelGate = Completer<void>();
        final pending = <int, String>{};
        var cancelCalls = 0;
        final t1 = now.add(const Duration(seconds: 60));
        final t2 = now.add(const Duration(seconds: 45));

        notifHandler = (call) async {
          switch (call.method) {
            case 'initialize':
            case 'areNotificationsEnabled':
            case 'canScheduleExactNotifications':
              return true;
            case 'cancel':
              cancelCalls++;
              final id = (call.arguments as Map)['id'] as int;
              if (cancelCalls == 1) {
                await firstCancelGate.future;
              }
              pending.remove(id);
              return null;
            case 'zonedSchedule':
              final args = call.arguments as Map;
              pending[args['id'] as int] =
                  args['scheduledDateTimeISO8601'] as String;
              return null;
            default:
              return null;
          }
        };

        final alert = makeAlert(now: () => now);
        addTearDown(alert.dispose);
        alert.schedule(t1);
        await _flushAsync();

        alert.cancel();
        alert.schedule(t2);

        firstCancelGate.complete();
        await _flushAsync();

        expect(pending.length, 1);
        expect(
          DateTime.parse(pending.values.single).toUtc().millisecondsSinceEpoch,
          t2.millisecondsSinceEpoch,
        );
        expect(recorded.where((c) => c.method == 'zonedSchedule').length, 1);
      },
    );

    test(
      'cancel called while zonedSchedule is in flight leaves nothing pending',
      () async {
        final now = DateTime.now().toUtc();
        final scheduleGate = Completer<void>();
        final scheduleStarted = Completer<void>();
        final pending = <int, String>{};

        notifHandler = (call) async {
          switch (call.method) {
            case 'initialize':
            case 'areNotificationsEnabled':
            case 'canScheduleExactNotifications':
              return true;
            case 'cancel':
              final id = (call.arguments as Map)['id'] as int;
              pending.remove(id);
              return null;
            case 'zonedSchedule':
              if (!scheduleStarted.isCompleted) {
                scheduleStarted.complete();
              }
              await scheduleGate.future;
              final args = call.arguments as Map;
              pending[args['id'] as int] =
                  args['scheduledDateTimeISO8601'] as String;
              return null;
            default:
              return null;
          }
        };

        final alert = makeAlert(now: () => now);
        addTearDown(alert.dispose);
        alert.schedule(now.add(const Duration(seconds: 60)));
        await scheduleStarted.future;

        alert.cancel();
        await _flushAsync();

        scheduleGate.complete();
        await _flushAsync();

        expect(pending, isEmpty);
        expect(recorded.last.method, 'cancel');
      },
    );

    test('failed initialize is caught and retried on the next call', () async {
      final now = DateTime.now().toUtc();
      var initAttempts = 0;

      notifHandler = (call) async {
        if (call.method == 'initialize') {
          initAttempts++;
          if (initAttempts == 1) {
            throw PlatformException(code: 'INIT_ERR', message: 'boom');
          }
          return true;
        }
        if (call.method == 'canScheduleExactNotifications') return true;
        return null;
      };

      final alert = makeAlert(now: () => now);
      addTearDown(alert.dispose);
      expect(
        () => alert.schedule(now.add(const Duration(seconds: 60))),
        returnsNormally,
      );
      await _flushAsync();

      expect(initAttempts, 1);
      expect(recorded.where((c) => c.method == 'zonedSchedule'), isEmpty);

      alert.schedule(now.add(const Duration(seconds: 60)));
      await _flushAsync();

      expect(initAttempts, 2);
      expect(recorded.where((c) => c.method == 'zonedSchedule').length, 1);
    });

    test('initialize returning false is retried on the next call', () async {
      final now = DateTime.now().toUtc();
      var initAttempts = 0;

      notifHandler = (call) async {
        if (call.method == 'initialize') {
          initAttempts++;
          return initAttempts > 1;
        }
        if (call.method == 'canScheduleExactNotifications') return true;
        return null;
      };

      final alert = makeAlert(now: () => now);
      addTearDown(alert.dispose);
      alert.schedule(now.add(const Duration(seconds: 60)));
      await _flushAsync();

      expect(initAttempts, 1);
      expect(recorded.where((c) => c.method == 'zonedSchedule'), isEmpty);

      alert.schedule(now.add(const Duration(seconds: 60)));
      await _flushAsync();

      expect(initAttempts, 2);
      expect(recorded.where((c) => c.method == 'zonedSchedule').length, 1);
    });

    test(
      'errors during schedule and cancel do not throw or block subsequent calls',
      () async {
        final now = DateTime.now().toUtc();
        var schedAttempts = 0;
        var cancelAttempts = 0;

        notifHandler = (call) async {
          switch (call.method) {
            case 'initialize':
            case 'canScheduleExactNotifications':
              return true;
            case 'cancel':
              cancelAttempts++;
              if (cancelAttempts == 1) {
                throw PlatformException(code: 'CANCEL_ERR');
              }
              return null;
            case 'zonedSchedule':
              schedAttempts++;
              if (schedAttempts == 1) {
                throw PlatformException(code: 'SCHED_ERR');
              }
              return null;
            default:
              return null;
          }
        };

        final alert = makeAlert(now: () => now);
        addTearDown(alert.dispose);
        alert.schedule(now.add(const Duration(seconds: 60)));
        await _flushAsync();
        expect(schedAttempts, 1);

        alert.cancel();
        await _flushAsync();
        expect(cancelAttempts, 2);

        alert.schedule(now.add(const Duration(seconds: 30)));
        await _flushAsync();
        expect(schedAttempts, 2);
      },
    );
  });

  group('Permission prompt and lifecycle', () {
    test(
      'asks on the first rest only, not on the second rest, and not after restart',
      () async {
        final askedStore = InMemoryConsentStore();
        final dismissedStore = InMemoryConsentStore();
        var requestCount = 0;
        notifHandler = (call) async {
          switch (call.method) {
            case 'initialize':
            case 'areNotificationsEnabled':
            case 'canScheduleExactNotifications':
              return true;
            case 'requestNotificationsPermission':
              requestCount++;
              return true;
            default:
              return null;
          }
        };

        final now = DateTime.now().toUtc();
        final alert1 = makeAlert(
          now: () => now,
          askedStore: askedStore,
          dismissedStore: dismissedStore,
        );
        addTearDown(alert1.dispose);

        alert1.schedule(now.add(const Duration(seconds: 60)));
        await _flushAsync();
        expect(requestCount, 1);
        expect(await askedStore.hasAccepted(), isTrue);

        // Second rest does not ask again.
        alert1.schedule(now.add(const Duration(seconds: 90)));
        await _flushAsync();
        expect(requestCount, 1);

        // Simulated restart with same store does not ask again.
        final alert2 = makeAlert(
          now: () => now,
          askedStore: askedStore,
          dismissedStore: dismissedStore,
        );
        addTearDown(alert2.dispose);
        alert2.schedule(now.add(const Duration(seconds: 60)));
        await _flushAsync();
        expect(requestCount, 1);
      },
    );

    test(
      'skipping while permission dialog is unanswered takes effect immediately and leaves nothing pending after grant',
      () async {
        final dialogGate = Completer<bool>();
        final pending = <int, String>{};
        var now = DateTime.now().toUtc();

        notifHandler = (call) async {
          switch (call.method) {
            case 'initialize':
            case 'areNotificationsEnabled':
            case 'canScheduleExactNotifications':
              return true;
            case 'requestNotificationsPermission':
              return dialogGate.future;
            case 'cancel':
              pending.remove((call.arguments as Map)['id'] as int);
              return null;
            case 'zonedSchedule':
              final args = call.arguments as Map;
              pending[args['id'] as int] =
                  args['scheduledDateTimeISO8601'] as String;
              return null;
            default:
              return null;
          }
        };

        final alert = makeAlert(
          now: () => now,
          askedStore: InMemoryConsentStore(),
        );
        addTearDown(alert.dispose);

        alert.schedule(now.add(const Duration(seconds: 60)));
        await _flushAsync();
        expect(pending.length, 1);

        // Skip while the dialog is still unanswered.
        alert.cancel();
        await _flushAsync();
        expect(pending, isEmpty);

        // User grants later: must NOT reschedule the skipped rest.
        dialogGate.complete(true);
        await _flushAsync();
        expect(pending, isEmpty);
        expect(recorded.where((c) => c.method == 'zonedSchedule').length, 1);
      },
    );

    test(
      'granting permission while the same rest is still pending and ahead schedules it again',
      () async {
        final dialogGate = Completer<bool>();
        final now = DateTime.now().toUtc();
        final endsAt = now.add(const Duration(seconds: 60));

        notifHandler = (call) async {
          switch (call.method) {
            case 'initialize':
            case 'areNotificationsEnabled':
            case 'canScheduleExactNotifications':
              return true;
            case 'requestNotificationsPermission':
              return dialogGate.future;
            default:
              return null;
          }
        };

        final alert = makeAlert(
          now: () => now,
          askedStore: InMemoryConsentStore(),
        );
        addTearDown(alert.dispose);

        alert.schedule(endsAt);
        await _flushAsync();
        expect(recorded.where((c) => c.method == 'zonedSchedule').length, 1);

        dialogGate.complete(true);
        await _flushAsync();
        expect(recorded.where((c) => c.method == 'zonedSchedule').length, 2);
        expect(alert.shouldShowPermissionHint.value, isFalse);
      },
    );

    test(
      'granting permission after end passed or rest replaced does not reschedule old rest',
      () async {
        final dialogGate = Completer<bool>();
        var now = DateTime.now().toUtc();
        final t1 = now.add(const Duration(seconds: 60));

        notifHandler = (call) async {
          switch (call.method) {
            case 'initialize':
            case 'areNotificationsEnabled':
            case 'canScheduleExactNotifications':
              return true;
            case 'requestNotificationsPermission':
              return dialogGate.future;
            default:
              return null;
          }
        };

        final alert = makeAlert(
          now: () => now,
          askedStore: InMemoryConsentStore(),
        );
        addTearDown(alert.dispose);

        alert.schedule(t1);
        await _flushAsync();
        expect(recorded.where((c) => c.method == 'zonedSchedule').length, 1);

        // Advance past t1 before user grants.
        now = t1.add(const Duration(seconds: 5));
        dialogGate.complete(true);
        await _flushAsync();
        expect(recorded.where((c) => c.method == 'zonedSchedule').length, 1);
      },
    );

    test(
      'granting permission after a newer rest replaced the first does not reschedule the old rest',
      () async {
        final dialogGate = Completer<bool>();
        final now = DateTime.now().toUtc();
        final t1 = now.add(const Duration(seconds: 60));
        final t2 = now.add(const Duration(seconds: 120));

        notifHandler = (call) async {
          switch (call.method) {
            case 'initialize':
            case 'areNotificationsEnabled':
            case 'canScheduleExactNotifications':
              return true;
            case 'requestNotificationsPermission':
              return dialogGate.future;
            default:
              return null;
          }
        };

        final alert = makeAlert(
          now: () => now,
          askedStore: InMemoryConsentStore(),
        );
        addTearDown(alert.dispose);

        alert.schedule(t1);
        await _flushAsync();
        alert.schedule(t2);
        await _flushAsync();
        expect(recorded.where((c) => c.method == 'zonedSchedule').length, 2);

        dialogGate.complete(true);
        await _flushAsync();
        expect(recorded.where((c) => c.method == 'zonedSchedule').length, 2);
      },
    );

    test(
      'logging a set completes while permission dialog is still unanswered',
      () async {
        final dialogGate = Completer<bool>();
        notifHandler = (call) async {
          switch (call.method) {
            case 'initialize':
            case 'areNotificationsEnabled':
            case 'canScheduleExactNotifications':
              return true;
            case 'requestNotificationsPermission':
              return dialogGate.future;
            default:
              return null;
          }
        };

        final repo = _MockWorkoutRepo();
        final routine = Routine(
          id: 'r-1',
          name: 'Push',
          exercises: const [
            RoutineExercise(
              id: 're-1',
              exerciseId: 'ex-1',
              name: 'Bench',
              muscleGroup: MuscleGroup.chest,
              sortOrder: 1,
              targetSets: 3,
              targetRepsMin: 8,
              startWeightKg: 40,
            ),
          ],
        );
        when(() => repo.active()).thenAnswer((_) async => null);
        when(() => repo.previous(any())).thenAnswer((_) async => null);
        when(
          () => repo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-1',
          ),
        ).thenAnswer(
          (_) async => WorkoutSession(
            id: 's-1',
            routineId: 'r-1',
            startTime: DateTime(2026, 12, 28, 10),
            status: 'in_progress',
            localDate: '2026-12-28',
            sets: const [],
          ),
        );
        when(
          () => repo.logSet('s-1', any()),
        ).thenAnswer((inv) async => inv.positionalArguments[1] as LoggedSet);

        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(repo),
            liftRepositoryProvider.overrideWithValue(
              const EmptyLiftRepository(),
            ),
            restAlertPermissionAskedStoreProvider.overrideWithValue(
              InMemoryConsentStore(),
            ),
            restAlertHintDismissedStoreProvider.overrideWithValue(
              InMemoryConsentStore(),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(activeWorkoutControllerProvider.notifier)
            .start(routine);
        await container.read(activeWorkoutControllerProvider.notifier).logSet();

        final state = container.read(activeWorkoutControllerProvider).value!;
        expect(state.exercises.first.logged.length, 1);
        expect(dialogGate.isCompleted, isFalse);

        dialogGate.complete(false);
        await _flushAsync();
        container.read(restTimerProvider).stop();
      },
    );

    test(
      'denying sets hint visible immediately; dismiss persists; resume with permission hides it',
      () async {
        final askedStore = InMemoryConsentStore();
        final dismissedStore = InMemoryConsentStore();
        var enabled = false;

        notifHandler = (call) async {
          switch (call.method) {
            case 'initialize':
            case 'canScheduleExactNotifications':
              return true;
            case 'requestNotificationsPermission':
              return false;
            case 'areNotificationsEnabled':
              return enabled;
            case 'openAppNotificationSettings':
              return true;
            default:
              return null;
          }
        };

        final now = DateTime.now().toUtc();
        final alert = makeAlert(
          now: () => now,
          askedStore: askedStore,
          dismissedStore: dismissedStore,
        );
        addTearDown(alert.dispose);

        // Before asking, refresh does nothing and hint stays hidden.
        alert.refreshPermissionStatus();
        await _flushAsync();
        expect(alert.shouldShowPermissionHint.value, isFalse);
        expect(recorded, isEmpty);

        alert.schedule(now.add(const Duration(seconds: 60)));
        await _flushAsync();
        expect(alert.shouldShowPermissionHint.value, isTrue);

        alert.openNotificationSettings();
        await _flushAsync();
        expect(
          recorded.where((c) => c.method == 'openAppNotificationSettings'),
          hasLength(1),
        );

        // Turning permission on and refreshing hides the hint.
        enabled = true;
        alert.refreshPermissionStatus();
        await _flushAsync();
        expect(alert.shouldShowPermissionHint.value, isFalse);

        // Turning permission off again brings it back until dismissed.
        enabled = false;
        alert.refreshPermissionStatus();
        await _flushAsync();
        expect(alert.shouldShowPermissionHint.value, isTrue);

        alert.dismissPermissionHint();
        await _flushAsync();
        expect(alert.shouldShowPermissionHint.value, isFalse);
        expect(await dismissedStore.hasAccepted(), isTrue);

        // Restart with same stores: stays dismissed.
        final alert2 = makeAlert(
          now: () => now,
          askedStore: askedStore,
          dismissedStore: dismissedStore,
        );
        addTearDown(alert2.dispose);
        alert2.refreshPermissionStatus();
        await _flushAsync();
        expect(alert2.shouldShowPermissionHint.value, isFalse);
      },
    );
  });

  group('Fallbacks: notifications denied', () {
    test(
      'does not vibrate before zero; vibrates once with pattern at zero when app is open',
      () async {
        var now = DateTime.now().toUtc();
        final endsAt = now.add(const Duration(seconds: 60));
        notifHandler = (call) async {
          switch (call.method) {
            case 'initialize':
            case 'canScheduleExactNotifications':
              return true;
            case 'areNotificationsEnabled':
              return false;
            default:
              return null;
          }
        };

        final alert = makeAlert(
          now: () => now,
          lifecycleState: () => AppLifecycleState.resumed,
        );
        addTearDown(alert.dispose);

        alert.schedule(endsAt);
        await _flushAsync();
        expect(vibrations, isEmpty);

        // RestTimer can finish up to 1s early; that counts as on time.
        now = endsAt.subtract(const Duration(milliseconds: 900));
        alert.countdownFinished(endsAt);
        await _flushAsync();

        expect(vibrations.length, 1);
        expect(vibrations.single.method, 'vibrate');
        final args = Map<String, dynamic>.from(
          vibrations.single.arguments as Map,
        );
        expect(args['pattern'], _expectedPattern);
        expect(args['repeat'], -1);
      },
    );

    test('treats null lifecycle state as open and vibrates at zero', () async {
      var now = DateTime.now().toUtc();
      final endsAt = now.add(const Duration(seconds: 60));
      notifHandler = (call) async {
        if (call.method == 'initialize') return true;
        if (call.method == 'areNotificationsEnabled') return false;
        return null;
      };

      final alert = makeAlert(now: () => now, lifecycleState: () => null);
      addTearDown(alert.dispose);

      alert.schedule(endsAt);
      await _flushAsync();

      now = endsAt;
      alert.countdownFinished(endsAt);
      await _flushAsync();
      expect(vibrations.length, 1);
    });

    test('does not vibrate when app is in background', () async {
      var now = DateTime.now().toUtc();
      final endsAt = now.add(const Duration(seconds: 60));
      notifHandler = (call) async {
        if (call.method == 'initialize') return true;
        if (call.method == 'areNotificationsEnabled') return false;
        return null;
      };

      final alert = makeAlert(
        now: () => now,
        lifecycleState: () => AppLifecycleState.paused,
      );
      addTearDown(alert.dispose);

      alert.schedule(endsAt);
      await _flushAsync();

      now = endsAt;
      alert.countdownFinished(endsAt);
      await _flushAsync();
      expect(vibrations, isEmpty);
    });

    test('does not vibrate when countdown is noticed late', () async {
      final endsAt = DateTime.now().toUtc();
      var now = endsAt.subtract(const Duration(seconds: 60));
      notifHandler = (call) async {
        if (call.method == 'initialize') return true;
        if (call.method == 'areNotificationsEnabled') return false;
        return null;
      };

      final alert = makeAlert(
        now: () => now,
        lifecycleState: () => AppLifecycleState.resumed,
      );
      addTearDown(alert.dispose);

      alert.schedule(endsAt);
      await _flushAsync();

      now = endsAt.add(const Duration(seconds: 10));
      alert.countdownFinished(endsAt);
      await _flushAsync();
      expect(vibrations, isEmpty);
    });

    test(
      'adjustment to zero (alertNow) when denied and open vibrates once and does not show notification',
      () async {
        final now = DateTime.now().toUtc();
        notifHandler = (call) async {
          if (call.method == 'initialize') return true;
          if (call.method == 'areNotificationsEnabled') return false;
          return null;
        };

        final alert = makeAlert(
          now: () => now,
          lifecycleState: () => AppLifecycleState.resumed,
        );
        addTearDown(alert.dispose);

        alert.alertNow();
        await _flushAsync();

        expect(vibrations.length, 1);
        final args = Map<String, dynamic>.from(
          vibrations.single.arguments as Map,
        );
        expect(args['pattern'], _expectedPattern);
        expect(args['repeat'], -1);
        expect(recorded.where((c) => c.method == 'show'), isEmpty);
      },
    );
  });

  group('Fallbacks: exact alarms unavailable', () {
    test(
      'schedules with inexactAllowWhileIdle; at zero with app open vibrates and cancels',
      () async {
        var now = DateTime.now().toUtc();
        final endsAt = now.add(const Duration(seconds: 60));
        notifHandler = (call) async {
          switch (call.method) {
            case 'initialize':
            case 'areNotificationsEnabled':
              return true;
            case 'canScheduleExactNotifications':
              return false;
            default:
              return null;
          }
        };

        final alert = makeAlert(
          now: () => now,
          lifecycleState: () => AppLifecycleState.resumed,
        );
        addTearDown(alert.dispose);

        alert.schedule(endsAt);
        await _flushAsync();

        final schedCall = recorded.singleWhere(
          (c) => c.method == 'zonedSchedule',
        );
        final specifics = Map<String, dynamic>.from(
          (schedCall.arguments as Map)['platformSpecifics'] as Map,
        );
        expect(specifics['scheduleMode'], 'inexactAllowWhileIdle');
        expect(vibrations, isEmpty);

        recorded.clear();
        now = endsAt;
        alert.countdownFinished(endsAt);
        await _flushAsync();

        expect(vibrations.length, 1);
        final vArgs = Map<String, dynamic>.from(
          vibrations.single.arguments as Map,
        );
        expect(vArgs['pattern'], _expectedPattern);
        expect(vArgs['repeat'], -1);
        expect(recorded.where((c) => c.method == 'cancel'), hasLength(1));
      },
    );

    test(
      'in background neither vibrates nor cancels the inexact notification',
      () async {
        var now = DateTime.now().toUtc();
        final endsAt = now.add(const Duration(seconds: 60));
        var lifecycle = AppLifecycleState.resumed;
        notifHandler = (call) async {
          switch (call.method) {
            case 'initialize':
            case 'areNotificationsEnabled':
              return true;
            case 'canScheduleExactNotifications':
              return false;
            default:
              return null;
          }
        };

        final alert = makeAlert(
          now: () => now,
          lifecycleState: () => lifecycle,
        );
        addTearDown(alert.dispose);

        alert.schedule(endsAt);
        await _flushAsync();
        recorded.clear();

        lifecycle = AppLifecycleState.paused;
        now = endsAt;
        alert.countdownFinished(endsAt);
        await _flushAsync();

        expect(vibrations, isEmpty);
        expect(recorded.where((c) => c.method == 'cancel'), isEmpty);
      },
    );

    test(
      'cancelling after in-app vibration does not cancel a newer rest scheduled meanwhile',
      () async {
        var now = DateTime.now().toUtc();
        final t1 = now.add(const Duration(seconds: 60));
        final t2 = now.add(const Duration(seconds: 120));
        final vibrateGate = Completer<void>();
        final vibrateStarted = Completer<void>();
        final pending = <int, String>{};

        notifHandler = (call) async {
          switch (call.method) {
            case 'initialize':
            case 'areNotificationsEnabled':
              return true;
            case 'canScheduleExactNotifications':
              return false;
            case 'cancel':
              pending.remove((call.arguments as Map)['id'] as int);
              return null;
            case 'zonedSchedule':
              final args = call.arguments as Map;
              pending[args['id'] as int] =
                  args['scheduledDateTimeISO8601'] as String;
              return null;
            default:
              return null;
          }
        };
        vibrationHandler = (call) async {
          if (!vibrateStarted.isCompleted) vibrateStarted.complete();
          await vibrateGate.future;
          return null;
        };

        final alert = makeAlert(
          now: () => now,
          lifecycleState: () => AppLifecycleState.resumed,
        );
        addTearDown(alert.dispose);

        alert.schedule(t1);
        await _flushAsync();

        now = t1;
        alert.countdownFinished(t1);
        await vibrateStarted.future;

        // Newer rest scheduled while vibration is still playing.
        alert.schedule(t2);
        vibrateGate.complete();
        await _flushAsync();

        expect(pending.length, 1);
        expect(
          DateTime.parse(pending.values.single).toUtc().millisecondsSinceEpoch,
          t2.millisecondsSinceEpoch,
        );
      },
    );

    test(
      'adjustment to zero (alertNow) with permission and exact unavailable shows notification and does not vibrate',
      () async {
        final now = DateTime.now().toUtc();
        notifHandler = (call) async {
          switch (call.method) {
            case 'initialize':
            case 'areNotificationsEnabled':
              return true;
            case 'canScheduleExactNotifications':
              return false;
            default:
              return null;
          }
        };

        final alert = makeAlert(
          now: () => now,
          lifecycleState: () => AppLifecycleState.resumed,
        );
        addTearDown(alert.dispose);

        alert.alertNow();
        await _flushAsync();

        expect(recorded.where((c) => c.method == 'show'), hasLength(1));
        expect(vibrations, isEmpty);
      },
    );
  });

  group('Error resilience', () {
    test(
      'status check errors fall back to scheduling as normal without throwing',
      () async {
        final now = DateTime.now().toUtc();
        notifHandler = (call) async {
          if (call.method == 'initialize') return true;
          if (call.method == 'areNotificationsEnabled' ||
              call.method == 'canScheduleExactNotifications') {
            throw PlatformException(code: 'STATUS_ERR');
          }
          return null;
        };

        final alert = makeAlert(now: () => now);
        addTearDown(alert.dispose);

        alert.schedule(now.add(const Duration(seconds: 60)));
        await _flushAsync();

        final sched = recorded.singleWhere((c) => c.method == 'zonedSchedule');
        final specifics = Map<String, dynamic>.from(
          (sched.arguments as Map)['platformSpecifics'] as Map,
        );
        expect(specifics['scheduleMode'], 'alarmClock');
        expect(vibrations, isEmpty);
      },
    );

    test(
      'permission request error does not block scheduling or show hint',
      () async {
        final now = DateTime.now().toUtc();
        notifHandler = (call) async {
          switch (call.method) {
            case 'initialize':
            case 'canScheduleExactNotifications':
              return true;
            case 'requestNotificationsPermission':
              throw PlatformException(code: 'REQ_ERR');
            default:
              return null;
          }
        };

        final alert = makeAlert(
          now: () => now,
          askedStore: InMemoryConsentStore(),
        );
        addTearDown(alert.dispose);

        alert.schedule(now.add(const Duration(seconds: 60)));
        await _flushAsync();

        expect(
          recorded.where((c) => c.method == 'zonedSchedule'),
          hasLength(1),
        );
        expect(alert.shouldShowPermissionHint.value, isFalse);
      },
    );

    test('vibrate error does not throw or break subsequent calls', () async {
      var now = DateTime.now().toUtc();
      final endsAt = now.add(const Duration(seconds: 60));
      notifHandler = (call) async {
        if (call.method == 'initialize') return true;
        if (call.method == 'areNotificationsEnabled') return false;
        return null;
      };
      vibrationHandler = (call) async {
        throw PlatformException(code: 'VIB_ERR');
      };

      final alert = makeAlert(now: () => now);
      addTearDown(alert.dispose);

      alert.schedule(endsAt);
      await _flushAsync();
      recorded.clear();

      now = endsAt;
      expect(() => alert.countdownFinished(endsAt), returnsNormally);
      await _flushAsync();
      expect(vibrations.length, 1);

      alert.cancel();
      await _flushAsync();
      expect(recorded.where((c) => c.method == 'cancel'), hasLength(1));
    });

    test('storage errors never break scheduling or hint state', () async {
      final now = DateTime.now().toUtc();
      final alert = makeAlert(
        now: () => now,
        askedStore: _ThrowingConsentStore(),
        dismissedStore: _ThrowingConsentStore(),
      );
      addTearDown(alert.dispose);

      alert.refreshPermissionStatus();
      alert.schedule(now.add(const Duration(seconds: 60)));
      alert.dismissPermissionHint();
      await _flushAsync();

      expect(recorded.where((c) => c.method == 'zonedSchedule'), hasLength(1));
      expect(alert.shouldShowPermissionHint.value, isFalse);
    });
  });

  group('LocalNotificationRestAlert (iOS)', () {
    test(
      'initializes with permission prompts off, requests alert and sound once, and re-schedules on grant',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        IOSFlutterLocalNotificationsPlugin.registerWith();
        final dialogGate = Completer<bool>();
        final askedStore = InMemoryConsentStore();
        // On iOS, requestPermissionsImpl returns NO when no permission is
        // requested, so initialize returns false even when setup succeeded.
        notifHandler = (call) async {
          switch (call.method) {
            case 'initialize':
              return false;
            case 'requestPermissions':
              return dialogGate.future;
            case 'checkPermissions':
              return {'isEnabled': false};
            default:
              return null;
          }
        };

        final now = DateTime.now().toUtc();
        final alert = makeAlert(now: () => now, askedStore: askedStore);
        addTearDown(alert.dispose);

        alert.schedule(now.add(const Duration(seconds: 60)));
        await _flushAsync();

        final initArgs = Map<String, dynamic>.from(
          recorded.firstWhere((c) => c.method == 'initialize').arguments as Map,
        );
        expect(initArgs['requestAlertPermission'], isFalse);
        expect(initArgs['requestSoundPermission'], isFalse);
        expect(initArgs['requestBadgePermission'], isFalse);
        expect(initArgs['defaultPresentAlert'], isTrue);
        expect(initArgs['defaultPresentBanner'], isTrue);
        expect(initArgs['defaultPresentSound'], isTrue);

        final reqArgs = Map<String, dynamic>.from(
          recorded.firstWhere((c) => c.method == 'requestPermissions').arguments
              as Map,
        );
        expect(reqArgs['alert'], isTrue);
        expect(reqArgs['sound'], isTrue);
        expect(reqArgs['badge'], isFalse);

        expect(recorded.where((c) => c.method == 'zonedSchedule').length, 1);

        // Granting re-schedules so iOS does not drop the pre-auth request.
        dialogGate.complete(true);
        await _flushAsync();
        expect(recorded.where((c) => c.method == 'zonedSchedule').length, 2);

        final schedArgs = Map<String, dynamic>.from(
          recorded.last.arguments as Map,
        );
        final specifics = Map<String, dynamic>.from(
          schedArgs['platformSpecifics'] as Map,
        );
        expect(specifics['presentAlert'], isTrue);
        expect(specifics['presentBanner'], isTrue);
        expect(specifics['presentSound'], isTrue);
      },
    );
  });
}
