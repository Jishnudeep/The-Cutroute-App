import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/features/workouts/rest_timer.dart';
import '../../test_utils/fake_rest_alert.dart';

void main() {
  group('RestTimer', () {
    test(
      'reports 60 then 45 after add(-15) using a fake clock and calls countdownFinished once at zero without cancelling',
      () async {
        var simulatedTime = DateTime(2026, 10, 23, 12, 0, 0);
        final alert = FakeRestAlert();

        final timer = RestTimer(now: () => simulatedTime, alert: alert);

        final reported = <int>[];
        final sub = timer.stream.listen(reported.add);

        timer.start(60);
        expect(timer.remainingSeconds, 60);
        expect(alert.scheduled, [DateTime(2026, 10, 23, 12, 1, 0)]);

        timer.add(-15);
        expect(timer.remainingSeconds, 45);
        expect(alert.scheduled.last, DateTime(2026, 10, 23, 12, 0, 45));

        // Advance clock by 45 seconds to reach 0
        simulatedTime = simulatedTime.add(const Duration(seconds: 45));
        timer.tick();

        expect(timer.remainingSeconds, 0);
        expect(alert.finished, [DateTime(2026, 10, 23, 12, 0, 45)]);
        expect(alert.cancelCount, 0);
        expect(alert.alertNowCount, 0);

        // Ticking again or subtracting after natural zero must not alert again
        timer.tick();
        timer.add(-15);
        expect(alert.finished.length, 1);
        expect(alert.alertNowCount, 0);
        expect(alert.cancelCount, 0);

        await sub.cancel();
        timer.dispose();
      },
    );

    test(
      'adjustment to zero calls alertNow once and further negative adjustments do not repeat',
      () {
        final simulatedTime = DateTime(2026, 10, 23, 12, 0, 0);
        final alert = FakeRestAlert();
        final timer = RestTimer(now: () => simulatedTime, alert: alert);

        timer.start(15);
        timer.add(-15);

        expect(timer.remainingSeconds, 0);
        expect(alert.alertNowCount, 1);
        expect(alert.finished, isEmpty);
        expect(alert.cancelCount, 0);

        timer.add(-15);
        timer.tick();
        expect(alert.alertNowCount, 1);
        expect(alert.finished, isEmpty);

        timer.dispose();
      },
    );

    test(
      'add leaving an already-passed countdown at zero before tick does not alert',
      () {
        var simulatedTime = DateTime(2026, 10, 23, 12, 0, 0);
        final alert = FakeRestAlert();
        final timer = RestTimer(now: () => simulatedTime, alert: alert);

        timer.start(15);
        // End time has already passed (alarm fired), Dart timer has not ticked.
        simulatedTime = simulatedTime.add(const Duration(seconds: 16));
        timer.add(-15);

        expect(timer.remainingSeconds, 0);
        expect(timer.isActive, isFalse);
        expect(alert.alertNowCount, 0);
        expect(alert.finished, isEmpty);

        timer.dispose();
      },
    );

    test('add at exact end time before tick does not alert', () {
      var simulatedTime = DateTime(2026, 10, 23, 12, 0, 0);
      final alert = FakeRestAlert();
      final timer = RestTimer(now: () => simulatedTime, alert: alert);

      timer.start(15);
      simulatedTime = simulatedTime.add(const Duration(seconds: 15));
      timer.add(-15);

      expect(timer.remainingSeconds, 0);
      expect(alert.alertNowCount, 0);
      expect(alert.finished, isEmpty);

      timer.dispose();
    });

    test(
      'add to zero while end is still a few hundred ms ahead still alerts',
      () {
        var simulatedTime = DateTime(2026, 10, 23, 12, 0, 0);
        final alert = FakeRestAlert();
        final timer = RestTimer(now: () => simulatedTime, alert: alert);

        timer.start(15);
        // remainingSeconds truncates to 0, but the countdown is still running.
        simulatedTime = simulatedTime.add(
          const Duration(seconds: 14, milliseconds: 600),
        );
        expect(timer.remainingSeconds, 0);
        timer.add(-15);

        expect(alert.alertNowCount, 1);
        expect(alert.finished, isEmpty);

        timer.dispose();
      },
    );

    test(
      'stop, start, add, tick and dispose after dispose are safe no-ops',
      () {
        final simulatedTime = DateTime(2026, 10, 23, 12, 0, 0);
        final alert = FakeRestAlert();
        final timer = RestTimer(now: () => simulatedTime, alert: alert);

        timer.start(60);
        timer.dispose();

        final scheduledBefore = alert.scheduled.length;
        final cancelBefore = alert.cancelCount;
        var periodicTimersCreated = 0;

        runZoned(
          () {
            expect(timer.stop, returnsNormally);
            expect(() => timer.start(30), returnsNormally);
            expect(() => timer.add(30), returnsNormally);
            expect(timer.tick, returnsNormally);
            expect(timer.dispose, returnsNormally);
          },
          zoneSpecification: ZoneSpecification(
            createPeriodicTimer: (self, parent, zone, period, callback) {
              periodicTimersCreated++;
              return parent.createPeriodicTimer(zone, period, callback);
            },
          ),
        );

        expect(periodicTimersCreated, 0);
        expect(alert.scheduled.length, scheduledBefore);
        expect(alert.cancelCount, cancelBefore);
        expect(alert.alertNowCount, 0);
        expect(alert.finished, isEmpty);
        expect(timer.isActive, isFalse);
        expect(timer.remainingSeconds, 0);
      },
    );

    test(
      'adding time to a finished countdown re-arms ticking and alerts for the new end',
      () {
        var simulatedTime = DateTime(2026, 10, 23, 12, 0, 0);
        final alert = FakeRestAlert();
        final timer = RestTimer(now: () => simulatedTime, alert: alert);

        timer.start(15);
        simulatedTime = simulatedTime.add(const Duration(seconds: 15));
        timer.tick();
        expect(alert.finished, [DateTime(2026, 10, 23, 12, 0, 15)]);

        timer.add(15);
        expect(timer.remainingSeconds, 15);
        expect(timer.isActive, isTrue);
        expect(alert.scheduled.last, DateTime(2026, 10, 23, 12, 0, 30));

        simulatedTime = simulatedTime.add(const Duration(seconds: 15));
        timer.tick();
        expect(timer.remainingSeconds, 0);
        expect(alert.finished, [
          DateTime(2026, 10, 23, 12, 0, 15),
          DateTime(2026, 10, 23, 12, 0, 30),
        ]);

        timer.dispose();
      },
    );

    test(
      'adding time after adjustment to zero re-arms and alerts for the new end',
      () {
        var simulatedTime = DateTime(2026, 10, 23, 12, 0, 0);
        final alert = FakeRestAlert();
        final timer = RestTimer(now: () => simulatedTime, alert: alert);

        timer.start(15);
        timer.add(-15);
        expect(alert.alertNowCount, 1);

        timer.add(30);
        expect(timer.isActive, isTrue);
        expect(timer.remainingSeconds, 30);
        expect(alert.scheduled.last, DateTime(2026, 10, 23, 12, 0, 30));

        simulatedTime = simulatedTime.add(const Duration(seconds: 30));
        timer.tick();
        expect(alert.finished, [DateTime(2026, 10, 23, 12, 0, 30)]);

        timer.dispose();
      },
    );

    test('stop calls cancel and tick after stop does not finish', () {
      var simulatedTime = DateTime(2026, 10, 23, 12, 0, 0);
      final alert = FakeRestAlert();
      final timer = RestTimer(now: () => simulatedTime, alert: alert);

      timer.start(60);
      timer.stop();
      expect(alert.cancelCount, 1);
      expect(timer.isActive, isFalse);

      simulatedTime = simulatedTime.add(const Duration(seconds: 120));
      timer.tick();
      expect(alert.finished, isEmpty);
      expect(alert.alertNowCount, 0);

      timer.dispose();
    });

    test('add when stopped starts and schedules', () {
      final simulatedTime = DateTime(2026, 10, 23, 12, 0, 0);
      final alert = FakeRestAlert();
      final timer = RestTimer(now: () => simulatedTime, alert: alert);

      timer.add(30);
      expect(timer.isActive, isTrue);
      expect(alert.scheduled, [DateTime(2026, 10, 23, 12, 0, 30)]);

      timer.dispose();
    });

    test(
      'after RestTimer is paused for 30 simulated seconds the remaining time drops by 30',
      () {
        var simulatedTime = DateTime(2026, 10, 23, 12, 0, 0);

        final timer = RestTimer(now: () => simulatedTime);

        timer.start(60);
        expect(timer.remainingSeconds, 60);

        // Simulate app backgrounding / pause: 30 seconds elapse without ticks
        simulatedTime = simulatedTime.add(const Duration(seconds: 30));

        // Clock difference ensures remaining time is 30, not stuck at 60
        expect(timer.remainingSeconds, 30);

        timer.dispose();
      },
    );
  });
}
