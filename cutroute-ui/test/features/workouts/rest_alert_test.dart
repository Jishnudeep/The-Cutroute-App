import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/features/workouts/rest_alert.dart';

const _channel = MethodChannel('dexterous.com/flutter/local_notifications');

class _RecordedCall {
  final String method;
  final dynamic arguments;
  const _RecordedCall(this.method, this.arguments);
}

Future<void> _flushAsync({int turns = 20}) async {
  for (var i = 0; i < turns; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<_RecordedCall> recorded;
  late Future<dynamic> Function(MethodCall call) handler;

  setUp(() {
    recorded = [];
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    AndroidFlutterLocalNotificationsPlugin.registerWith();
    handler = (call) async {
      if (call.method == 'initialize') return true;
      return null;
    };
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          recorded.add(_RecordedCall(call.method, call.arguments));
          return handler(call);
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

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
        expect(container.read(restAlertProvider), isA<NoRestAlert>());
      }
      expect(recorded, isEmpty);
    });

    test(
      'returns real alert on Android and iOS without initializing at read time',
      () {
        for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
          debugDefaultTargetPlatformOverride = platform;
          final container = ProviderContainer();
          addTearDown(container.dispose);
          final alert = container.read(restAlertProvider);
          expect(alert, isNot(isA<NoRestAlert>()));
        }
        expect(recorded, isEmpty);
      },
    );
  });

  group('LocalNotificationRestAlert (Android)', () {
    test(
      'schedule cancels fixed id then schedules exact UTC alarmClock with expected details',
      () async {
        final now = DateTime.now().toUtc();
        final endsAt = now.add(const Duration(seconds: 60));
        final alert = LocalNotificationRestAlert(now: () => now);

        alert.schedule(endsAt);
        await _flushAsync();

        expect(recorded.map((c) => c.method).toList(), [
          'initialize',
          'cancel',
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
          recorded[2].arguments as Map,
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
        // AndroidNotificationSoundSource.rawResource.index is 0.
        expect(specifics['soundSource'], 0);
        expect(specifics['enableVibration'], isTrue);
        expect(
          specifics['vibrationPattern'],
          Int64List.fromList(const [0, 500, 200, 500, 200, 800]),
        );
        expect(
          specifics['audioAttributesUsage'],
          AudioAttributesUsage.notification.value,
        );
        expect(specifics['category'], AndroidNotificationCategory.alarm.name);
        expect(specifics['visibility'], NotificationVisibility.public.index);
        expect(specifics['fullScreenIntent'], isFalse);
        expect(specifics['additionalFlags'], isNull);
      },
    );

    test(
      'alertNow cancels pending alarm then shows immediately with same id and details',
      () async {
        final now = DateTime.now().toUtc();
        final alert = LocalNotificationRestAlert(now: () => now);

        alert.schedule(now.add(const Duration(seconds: 60)));
        await _flushAsync();
        final schedId = (recorded.last.arguments as Map)['id'];
        final schedSpecifics = Map<String, dynamic>.from(
          (recorded.last.arguments as Map)['platformSpecifics'] as Map,
        )..remove('scheduleMode');

        recorded.clear();
        alert.alertNow();
        await _flushAsync();

        expect(recorded.map((c) => c.method).toList(), ['cancel', 'show']);
        final cancelArgs = Map<String, dynamic>.from(
          recorded[0].arguments as Map,
        );
        final showArgs = Map<String, dynamic>.from(
          recorded[1].arguments as Map,
        );
        expect(cancelArgs['id'], schedId);
        expect(showArgs['id'], schedId);
        expect(showArgs['title'], 'Rest done');
        expect(showArgs['body'], 'Back to your workout.');

        final showSpecifics = Map<String, dynamic>.from(
          showArgs['platformSpecifics'] as Map,
        );
        expect(showSpecifics, schedSpecifics);
      },
    );

    test(
      'countdownFinished does nothing and does not cancel or initialize',
      () async {
        final now = DateTime.now().toUtc();
        final alert = LocalNotificationRestAlert(now: () => now);

        alert.countdownFinished(now);
        await _flushAsync();

        expect(recorded, isEmpty);
      },
    );

    test(
      'schedule with past or present end time shows immediately instead of zonedSchedule',
      () async {
        final now = DateTime.now().toUtc();
        final alert = LocalNotificationRestAlert(now: () => now);

        alert.schedule(now.subtract(const Duration(seconds: 1)));
        await _flushAsync();

        expect(recorded.map((c) => c.method).toList(), [
          'initialize',
          'cancel',
          'show',
        ]);
        final showArgs = Map<String, dynamic>.from(
          recorded[2].arguments as Map,
        );
        expect(showArgs['title'], 'Rest done');
        expect(showArgs['body'], 'Back to your workout.');

        recorded.clear();
        alert.schedule(now);
        await _flushAsync();

        expect(recorded.map((c) => c.method).toList(), ['cancel', 'show']);
      },
    );

    test('cancel cancels the fixed notification id', () async {
      final now = DateTime.now().toUtc();
      final alert = LocalNotificationRestAlert(now: () => now);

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

        handler = (call) async {
          if (call.method == 'initialize') return true;
          if (call.method == 'cancel') {
            cancelCalls++;
            final id = (call.arguments as Map)['id'] as int;
            if (cancelCalls == 1) {
              await cancelGate.future;
            }
            pending.remove(id);
            return null;
          }
          if (call.method == 'zonedSchedule') {
            final args = call.arguments as Map;
            pending[args['id'] as int] =
                args['scheduledDateTimeISO8601'] as String;
            return null;
          }
          return null;
        };

        final alert = LocalNotificationRestAlert(now: () => now);
        alert.schedule(now.add(const Duration(seconds: 60)));
        await _flushAsync();

        // First cancel is paused; supersede with add, add, stop.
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

        handler = (call) async {
          if (call.method == 'initialize') return true;
          if (call.method == 'cancel') {
            cancelCalls++;
            final id = (call.arguments as Map)['id'] as int;
            if (cancelCalls == 1) {
              await firstCancelGate.future;
            }
            pending.remove(id);
            return null;
          }
          if (call.method == 'zonedSchedule') {
            final args = call.arguments as Map;
            pending[args['id'] as int] =
                args['scheduledDateTimeISO8601'] as String;
            return null;
          }
          return null;
        };

        final alert = LocalNotificationRestAlert(now: () => now);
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

        handler = (call) async {
          if (call.method == 'initialize') return true;
          if (call.method == 'cancel') {
            final id = (call.arguments as Map)['id'] as int;
            pending.remove(id);
            return null;
          }
          if (call.method == 'zonedSchedule') {
            if (!scheduleStarted.isCompleted) {
              scheduleStarted.complete();
            }
            await scheduleGate.future;
            final args = call.arguments as Map;
            pending[args['id'] as int] =
                args['scheduledDateTimeISO8601'] as String;
            return null;
          }
          return null;
        };

        final alert = LocalNotificationRestAlert(now: () => now);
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

      handler = (call) async {
        if (call.method == 'initialize') {
          initAttempts++;
          if (initAttempts == 1) {
            throw PlatformException(code: 'INIT_ERR', message: 'boom');
          }
          return true;
        }
        return null;
      };

      final alert = LocalNotificationRestAlert(now: () => now);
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

      handler = (call) async {
        if (call.method == 'initialize') {
          initAttempts++;
          return initAttempts > 1;
        }
        return null;
      };

      final alert = LocalNotificationRestAlert(now: () => now);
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

        handler = (call) async {
          if (call.method == 'initialize') return true;
          if (call.method == 'cancel') {
            cancelAttempts++;
            if (cancelAttempts == 1) {
              throw PlatformException(code: 'CANCEL_ERR');
            }
            return null;
          }
          if (call.method == 'zonedSchedule') {
            schedAttempts++;
            if (schedAttempts == 1) {
              throw PlatformException(code: 'SCHED_ERR');
            }
            return null;
          }
          return null;
        };

        final alert = LocalNotificationRestAlert(now: () => now);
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

  group('LocalNotificationRestAlert (iOS)', () {
    test(
      'initializes with all permission prompts off and still schedules when initialize returns false',
      () async {
        debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
        IOSFlutterLocalNotificationsPlugin.registerWith();
        // On iOS, requestPermissionsImpl returns NO when no permission is
        // requested, so initialize returns false even when setup succeeded.
        handler = (call) async {
          if (call.method == 'initialize') return false;
          return null;
        };

        final now = DateTime.now().toUtc();
        final alert = LocalNotificationRestAlert(now: () => now);
        alert.schedule(now.add(const Duration(seconds: 60)));
        await _flushAsync();

        expect(recorded.map((c) => c.method).toList(), [
          'initialize',
          'cancel',
          'zonedSchedule',
        ]);
        final initArgs = Map<String, dynamic>.from(
          recorded[0].arguments as Map,
        );
        expect(initArgs['requestAlertPermission'], isFalse);
        expect(initArgs['requestSoundPermission'], isFalse);
        expect(initArgs['requestBadgePermission'], isFalse);
        expect(initArgs['defaultPresentAlert'], isTrue);
        expect(initArgs['defaultPresentBanner'], isTrue);
        expect(initArgs['defaultPresentSound'], isTrue);

        final schedArgs = Map<String, dynamic>.from(
          recorded[2].arguments as Map,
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
