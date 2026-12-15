import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/features/workouts/rest_timer.dart';

void main() {
  group('RestTimer', () {
    test(
      'reports 60 then 45 after add(-15) using a fake clock and fires haptic once at zero',
      () async {
        var simulatedTime = DateTime(2026, 10, 23, 12, 0, 0);
        var hapticCount = 0;

        final timer = RestTimer(
          now: () => simulatedTime,
          onHaptic: () => hapticCount++,
        );

        final reported = <int>[];
        final sub = timer.stream.listen(reported.add);

        timer.start(60);
        expect(timer.remainingSeconds, 60);

        timer.add(-15);
        expect(timer.remainingSeconds, 45);

        // Advance clock by 45 seconds to reach 0
        simulatedTime = simulatedTime.add(const Duration(seconds: 45));
        timer.tick();

        expect(timer.remainingSeconds, 0);
        expect(hapticCount, 1);

        // Ticking again after zero must not fire haptic again
        timer.tick();
        expect(hapticCount, 1);

        await sub.cancel();
        timer.dispose();
      },
    );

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
