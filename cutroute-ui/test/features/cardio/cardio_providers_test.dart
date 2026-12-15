import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/features/cardio/cardio_models.dart';
import 'package:cutroute/features/cardio/cardio_providers.dart';
import 'package:cutroute/features/cardio/cardio_repository.dart';

class _MockCardioRepository extends Mock implements CardioRepository {}

void main() {
  test(
    'calling captured CardioController methods after invalidation returns early without throwing or hitting repository',
    () async {
      final repo = _MockCardioRepository();
      when(
        () => repo.listSteps(days: any(named: 'days')),
      ).thenAnswer((_) async => const []);
      when(
        () => repo.listSessions(days: any(named: 'days')),
      ).thenAnswer((_) async => const []);

      final fixedNow = DateTime(2026, 12, 14, 12, 0);
      final container = ProviderContainer(
        overrides: [
          cardioRepositoryProvider.overrideWithValue(repo),
          cardioClockProvider.overrideWithValue(() => fixedNow),
        ],
      );
      addTearDown(container.dispose);

      final controller = container.read(cardioControllerProvider.notifier);
      await Future<void>.delayed(Duration.zero);
      await Future<void>.delayed(Duration.zero);
      clearInteractions(repo);

      // Simulate sign-out invalidation leaving a previously captured controller.
      container.invalidate(cardioControllerProvider);

      final session = CardioSession(
        id: 's1',
        userId: 'u1',
        activityType: CardioType.running,
        intensity: CardioIntensity.moderate,
        durationMinutes: 30,
        date: '2026-12-14',
        createdAt: DateTime.utc(2026, 12, 14),
        updatedAt: DateTime.utc(2026, 12, 14),
      );

      await controller.refreshSessions();
      await controller.loadSteps();
      await controller.loadSessions();
      await controller.loadAll();
      await controller.refresh();
      await controller.onTabEntered();
      await controller.syncClockIfNeeded();
      await controller.deleteSession(session);
      await controller.saveSteps(stepCount: 5000, day: fixedNow);

      verifyZeroInteractions(repo);
    },
  );
}
