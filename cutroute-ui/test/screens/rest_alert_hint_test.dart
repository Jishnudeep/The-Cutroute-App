import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/utils/consent_store.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/workouts/active_workout_controller.dart';
import 'package:cutroute/features/workouts/rest_alert.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/active_workout_screen.dart';
import '../test_utils/fake_lift_repository.dart';
import '../test_utils/fake_rest_alert.dart';
import '../test_utils/layout_harness.dart';

const _notifChannel = MethodChannel(
  'dexterous.com/flutter/local_notifications',
);
const _hintCopy =
    'Notifications are off, so the rest alert can only vibrate while CutRoute is open.';

class _MockWorkoutRepo extends Mock implements WorkoutRepository {}

class _FakeLoggedSet extends Fake implements LoggedSet {}

const _routine = Routine(
  id: 'r-1',
  name: 'Push Day',
  exercises: [
    RoutineExercise(
      id: 're-1',
      exerciseId: 'ex-1',
      name: 'Bench Press',
      muscleGroup: MuscleGroup.chest,
      sortOrder: 1,
      targetSets: 3,
      targetRepsMin: 8,
      startWeightKg: 40,
    ),
  ],
);

WorkoutSession _session() => WorkoutSession(
  id: 's-1',
  routineId: 'r-1',
  startTime: DateTime.now().subtract(const Duration(minutes: 2)),
  status: 'in_progress',
  localDate: '2026-12-28',
  sets: const [],
);

Future<void> _pumpTurns(WidgetTester tester, {int turns = 20}) async {
  for (var i = 0; i < turns; i++) {
    await tester.pump();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    registerFallbackValue(_FakeLoggedSet());
    await loadSdkFonts();
  });

  late _MockWorkoutRepo repo;
  late List<String> notifMethods;
  late bool notificationsEnabled;
  late bool requestResult;

  setUp(() {
    repo = _MockWorkoutRepo();
    notifMethods = [];
    notificationsEnabled = false;
    requestResult = false;
    AndroidFlutterLocalNotificationsPlugin.registerWith();

    when(() => repo.active()).thenAnswer((_) async => null);
    when(() => repo.previous(any())).thenAnswer((_) async => null);
    when(
      () => repo.start(
        clientId: any(named: 'clientId'),
        routineId: 'r-1',
      ),
    ).thenAnswer((_) async => _session());
    when(
      () => repo.logSet('s-1', any()),
    ).thenAnswer((inv) async => inv.positionalArguments[1] as LoggedSet);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_notifChannel, (call) async {
          notifMethods.add(call.method);
          switch (call.method) {
            case 'initialize':
            case 'canScheduleExactNotifications':
            case 'openAppNotificationSettings':
              return true;
            case 'areNotificationsEnabled':
              return notificationsEnabled;
            case 'requestNotificationsPermission':
              return requestResult;
            default:
              return null;
          }
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_notifChannel, null);
  });

  Future<ProviderContainer> makeRealContainer({
    required ConsentStore askedStore,
    required ConsentStore dismissedStore,
  }) async {
    final container = ProviderContainer(
      overrides: [
        workoutRepositoryProvider.overrideWithValue(repo),
        liftRepositoryProvider.overrideWithValue(const EmptyLiftRepository()),
        restAlertPermissionAskedStoreProvider.overrideWithValue(askedStore),
        restAlertHintDismissedStoreProvider.overrideWithValue(dismissedStore),
      ],
    );
    await container
        .read(activeWorkoutControllerProvider.notifier)
        .start(_routine);
    return container;
  }

  testWidgets(
    'absent before asking and when granted; appears immediately after denial',
    (tester) async {
      final askedStore = InMemoryConsentStore();
      final dismissedStore = InMemoryConsentStore();
      final container = await makeRealContainer(
        askedStore: askedStore,
        dismissedStore: dismissedStore,
      );
      addTearDown(container.dispose);

      await pumpAtScale(
        tester,
        const ActiveWorkoutScreen(),
        container: container,
      );
      await tester.pumpAndSettle();

      expect(find.text(_hintCopy), findsNothing);
      expect(find.text('Open settings'), findsNothing);

      // Log a set to trigger the first rest and permission prompt (denied).
      await tester.tap(find.widgetWithText(ElevatedButton, 'Log set 1'));
      await _pumpTurns(tester);

      expect(find.text(_hintCopy), findsOneWidget);
      expect(find.text('Open settings'), findsOneWidget);

      // Stop periodic timer before widget test completes.
      container.read(restTimerProvider).stop();
    },
  );

  testWidgets('Open settings calls plugin; dismiss persists across restart', (
    tester,
  ) async {
    final askedStore = InMemoryConsentStore(accepted: true);
    final dismissedStore = InMemoryConsentStore();
    notificationsEnabled = false;

    final container1 = await makeRealContainer(
      askedStore: askedStore,
      dismissedStore: dismissedStore,
    );
    addTearDown(container1.dispose);

    await pumpAtScale(
      tester,
      const ActiveWorkoutScreen(),
      container: container1,
    );
    await _pumpTurns(tester);
    await tester.pumpAndSettle();

    expect(find.text(_hintCopy), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Open settings'));
    await _pumpTurns(tester);
    expect(notifMethods, contains('openAppNotificationSettings'));

    final dismissFinder = find.byTooltip('Dismiss notification hint');
    expect(dismissFinder, findsOneWidget);
    await tester.tap(dismissFinder);
    await _pumpTurns(tester);
    await tester.pumpAndSettle();

    expect(find.text(_hintCopy), findsNothing);
    expect(await dismissedStore.hasAccepted(), isTrue);

    // Simulated restart with same stores: stays dismissed.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    final container2 = await makeRealContainer(
      askedStore: askedStore,
      dismissedStore: dismissedStore,
    );
    addTearDown(container2.dispose);
    await pumpAtScale(
      tester,
      const ActiveWorkoutScreen(),
      container: container2,
    );
    await _pumpTurns(tester);
    await tester.pumpAndSettle();

    expect(find.text(_hintCopy), findsNothing);
  });

  testWidgets('disappears after app resumes with permission enabled', (
    tester,
  ) async {
    final askedStore = InMemoryConsentStore(accepted: true);
    final dismissedStore = InMemoryConsentStore();
    notificationsEnabled = false;

    final container = await makeRealContainer(
      askedStore: askedStore,
      dismissedStore: dismissedStore,
    );
    addTearDown(container.dispose);

    await pumpAtScale(
      tester,
      const ActiveWorkoutScreen(),
      container: container,
    );
    await _pumpTurns(tester);
    await tester.pumpAndSettle();
    expect(find.text(_hintCopy), findsOneWidget);

    // User turns notifications on in system settings and returns.
    notificationsEnabled = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await _pumpTurns(tester);
    await tester.pumpAndSettle();

    expect(find.text(_hintCopy), findsNothing);
  });

  testWidgets('hint is absent when permission is granted after asking', (
    tester,
  ) async {
    final askedStore = InMemoryConsentStore();
    final dismissedStore = InMemoryConsentStore();
    requestResult = true;
    notificationsEnabled = true;

    final container = await makeRealContainer(
      askedStore: askedStore,
      dismissedStore: dismissedStore,
    );
    addTearDown(container.dispose);

    await pumpAtScale(
      tester,
      const ActiveWorkoutScreen(),
      container: container,
    );
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(ElevatedButton, 'Log set 1'));
    await _pumpTurns(tester);

    expect(find.text(_hintCopy), findsNothing);
    container.read(restTimerProvider).stop();
  });

  testWidgets('quiet styling, live region, and >= 48dp targets', (
    tester,
  ) async {
    final fakeAlert = FakeRestAlert()..permissionHint.value = true;
    final container = ProviderContainer(
      overrides: [
        workoutRepositoryProvider.overrideWithValue(repo),
        liftRepositoryProvider.overrideWithValue(const EmptyLiftRepository()),
        restAlertProvider.overrideWithValue(fakeAlert),
      ],
    );
    addTearDown(container.dispose);
    await container
        .read(activeWorkoutControllerProvider.notifier)
        .start(_routine);

    final semanticsHandle = tester.ensureSemantics();
    try {
      await pumpAtScale(
        tester,
        const ActiveWorkoutScreen(),
        container: container,
      );
      await tester.pumpAndSettle();

      final textWidget = tester.widget<Text>(find.text(_hintCopy));
      expect(textWidget.style?.color, isNot(OrangeColors.error));
      expect(
        tester.getSemantics(find.text(_hintCopy)).flagsCollection.isLiveRegion,
        isTrue,
      );
      expectMinTapTarget(
        tester,
        find.widgetWithText(TextButton, 'Open settings'),
      );
      expectMinTapTarget(tester, find.byTooltip('Dismiss notification hint'));
    } finally {
      semanticsHandle.dispose();
    }
  });

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets(
      'ActiveWorkoutScreen with hint fits at 360x640 text scale $scale',
      (tester) async {
        final fakeAlert = FakeRestAlert()..permissionHint.value = true;
        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(repo),
            liftRepositoryProvider.overrideWithValue(
              const EmptyLiftRepository(),
            ),
            restAlertProvider.overrideWithValue(fakeAlert),
          ],
        );
        addTearDown(container.dispose);
        await container
            .read(activeWorkoutControllerProvider.notifier)
            .start(_routine);

        await pumpAtScale(
          tester,
          const ActiveWorkoutScreen(),
          width: 360,
          height: 640,
          textScale: scale,
          container: container,
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expect(find.text(_hintCopy), findsOneWidget);
        expect(find.text('Open settings'), findsOneWidget);
        expectMinTapTarget(
          tester,
          find.widgetWithText(TextButton, 'Open settings'),
        );
        expectMinTapTarget(tester, find.byTooltip('Dismiss notification hint'));
      },
    );
  }
}
