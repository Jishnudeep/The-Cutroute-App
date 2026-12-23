import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/core/theme/theme.dart';
import 'package:cutroute/core/widgets/error_banner.dart';
import 'package:cutroute/features/auth/auth_repository.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import '../test_utils/fake_lift_repository.dart';
import '../test_utils/fake_profile_repository.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/workouts/active_workout_controller.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/active_workout_screen.dart';
import 'package:cutroute/screens/muscle_recovery_screen.dart';
import 'package:cutroute/screens/routine_editor_screen.dart';
import 'package:cutroute/screens/sign_in_screen.dart';
import 'package:cutroute/screens/sign_up_screen.dart';
import 'package:cutroute/screens/workout_feedback_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../test_utils/wcag_contrast.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

class MockRoutineRepository extends Mock implements RoutineRepository {}

class MockWorkoutRepository extends Mock implements WorkoutRepository {}

class FakeRoutineDraft extends Fake implements RoutineDraft {}

class FakeLoggedSet extends Fake implements LoggedSet {}

void _expectBannerHasReadableContrast(WidgetTester tester, String message) {
  final textFinder = find.text(message);
  expect(textFinder, findsOneWidget);
  final bannerFinder = find.ancestor(
    of: textFinder,
    matching: find.byType(ErrorBanner),
  );
  expect(bannerFinder, findsOneWidget);

  final textWidget = tester.widget<Text>(textFinder);
  final textColor = textWidget.style?.color;
  expect(textColor, isNotNull);

  Color? bgColor;
  final boxes = find.descendant(
    of: bannerFinder,
    matching: find.byType(DecoratedBox),
  );
  for (final element in boxes.evaluate()) {
    final dec = (element.widget as DecoratedBox).decoration;
    if (dec is BoxDecoration &&
        dec.color != null &&
        dec.color != Colors.transparent) {
      bgColor = dec.color;
      break;
    }
  }
  expect(bgColor, isNotNull);
  expect(contrastRatio(textColor!, bgColor!), greaterThanOrEqualTo(4.5));
}

void main() {
  setUpAll(() {
    registerFallbackValue(FakeRoutineDraft());
    registerFallbackValue(FakeLoggedSet());
    registerFallbackValue(MuscleGroup.chest);
  });

  const offlineMsg = 'No connection. Check your internet and try again.';

  group('Offline and plain-language errors across screens', () {
    testWidgets('SignInScreen shows plain offline ErrorBanner', (tester) async {
      final authRepo = MockAuthRepository();
      when(() => authRepo.tokenStore).thenReturn(InMemoryTokenStore());
      when(
        () => authRepo.signIn(any(), any()),
      ).thenThrow(const ApiException.offline('The connection errored: XHR'));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [authRepositoryProvider.overrideWithValue(authRepo)],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const SignInScreen(),
          ),
        ),
      );

      await tester.enterText(find.byType(TextField).at(0), 'a@example.com');
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      await tester.tap(find.text('Sign In'));
      await tester.pumpAndSettle();

      expect(find.textContaining('XMLHttpRequest'), findsNothing);
      expect(find.textContaining('ApiException'), findsNothing);
      _expectBannerHasReadableContrast(tester, offlineMsg);
    });

    testWidgets('SignUpScreen shows plain offline ErrorBanner', (tester) async {
      final authRepo = MockAuthRepository();
      when(() => authRepo.tokenStore).thenReturn(InMemoryTokenStore());
      when(
        () => authRepo.signUp(any(), any()),
      ).thenThrow(const ApiException.offline('The connection errored: XHR'));

      await tester.pumpWidget(
        ProviderScope(
          overrides: [authRepositoryProvider.overrideWithValue(authRepo)],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const SignUpScreen(),
          ),
        ),
      );

      await tester.enterText(find.byType(TextField).at(0), 'a@example.com');
      await tester.enterText(find.byType(TextField).at(1), 'password123');
      await tester.enterText(find.byType(TextField).at(2), 'password123');
      await tester.ensureVisible(find.text('Sign Up'));
      await tester.tap(find.text('Sign Up'));
      await tester.pumpAndSettle();

      expect(find.textContaining('connection errored'), findsNothing);
      _expectBannerHasReadableContrast(tester, offlineMsg);
    });

    testWidgets(
      'WorkoutsRoutinesScreen shows plain offline text for routines and Retry rows for calendar and resume',
      (tester) async {
        final routineRepo = MockRoutineRepository();
        final workoutRepo = MockWorkoutRepository();
        when(() => routineRepo.list()).thenThrow(const ApiException.offline());
        when(
          () => workoutRepo.active(),
        ).thenThrow(const ApiException.offline());
        when(
          () => workoutRepo.calendar(any()),
        ).thenThrow(const ApiException.offline());

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              routineRepositoryProvider.overrideWithValue(routineRepo),
              workoutRepositoryProvider.overrideWithValue(workoutRepo),
              profileRepositoryProvider.overrideWithValue(
                FakeProfileRepository(),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const WorkoutsRoutinesScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text(offlineMsg), findsOneWidget);
        expect(find.text("Couldn't load. Try again"), findsAtLeastNWidgets(1));
      },
    );

    testWidgets(
      'RoutineEditorScreen shows plain offline ErrorBanner on save and joined 422 msg values',
      (tester) async {
        final routineRepo = MockRoutineRepository();
        when(() => routineRepo.searchExercises(any())).thenAnswer(
          (_) async => const [
            Exercise(
              id: 'ex-1',
              name: 'Bench Press',
              muscleGroup: MuscleGroup.chest,
            ),
          ],
        );

        var saveCall = 0;
        when(() => routineRepo.create(any())).thenAnswer((_) async {
          saveCall++;
          if (saveCall == 1) {
            throw const ApiException.offline();
          }
          throw const ApiException.validation(
            'Input should be less than or equal to 100. Field required',
          );
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              routineRepositoryProvider.overrideWithValue(routineRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const RoutineEditorScreen(),
            ),
          ),
        );

        await tester.enterText(find.byType(TextField).first, 'Push Day');
        await tester.tap(find.text('Add Exercise'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bench Press'));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text('Save Routine'));
        await tester.tap(find.text('Save Routine'));
        await tester.pumpAndSettle();

        _expectBannerHasReadableContrast(tester, offlineMsg);

        await tester.ensureVisible(find.text('Save Routine'));
        await tester.tap(find.text('Save Routine'));
        await tester.pumpAndSettle();

        expect(find.textContaining('[{'), findsNothing);
        _expectBannerHasReadableContrast(
          tester,
          'Input should be less than or equal to 100. Field required',
        );
      },
    );

    testWidgets('Exercise picker shows plain offline message on search error', (
      tester,
    ) async {
      final routineRepo = MockRoutineRepository();
      when(
        () => routineRepo.searchExercises(any()),
      ).thenThrow(const ApiException.offline());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [routineRepositoryProvider.overrideWithValue(routineRepo)],
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const RoutineEditorScreen(),
          ),
        ),
      );

      await tester.tap(find.text('Add Exercise'));
      await tester.pumpAndSettle();

      expect(find.text(offlineMsg), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
    });

    testWidgets(
      'ActiveWorkoutScreen start failure with offline shows plain connection message',
      (tester) async {
        final workoutRepo = MockWorkoutRepository();
        when(
          () => workoutRepo.active(),
        ).thenThrow(const ApiException.offline());

        const routine = Routine(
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
            ),
          ],
        );

        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            liftRepositoryProvider.overrideWithValue(
              const EmptyLiftRepository(),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(activeWorkoutControllerProvider.notifier)
            .start(routine);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const ActiveWorkoutScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.text(
            "Couldn't start your workout. Check your connection and try again.",
          ),
          findsOneWidget,
        );
        expect(find.textContaining('ApiException'), findsNothing);
      },
    );

    testWidgets(
      'ActiveWorkoutScreen failing then succeeding logSet keeps stepper values, puts ErrorBanner above Log set outside scroll area, keeps set dot unlogged, and retries once with same clientId',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.5;
        addTearDown(() => tester.view.resetPhysicalSize());

        final workoutRepo = MockWorkoutRepository();
        final session = WorkoutSession(
          id: 'sess-1',
          routineId: 'r-1',
          startTime: DateTime.now().subtract(const Duration(minutes: 2)),
          status: 'in_progress',
          localDate: '2026-12-12',
        );
        const routine = Routine(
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
              targetRepsMin: 10,
              startWeightKg: 20.0,
            ),
          ],
        );

        when(() => workoutRepo.active()).thenAnswer((_) async => null);
        when(
          () => workoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-1',
          ),
        ).thenAnswer((_) async => session);
        when(() => workoutRepo.previous('ex-1')).thenAnswer((_) async => null);

        final loggedAttempts = <LoggedSet>[];
        when(() => workoutRepo.logSet(any(), any())).thenAnswer((inv) async {
          final s = inv.positionalArguments[1] as LoggedSet;
          loggedAttempts.add(s);
          if (loggedAttempts.length == 1) {
            throw const ApiException.offline();
          }
          return s;
        });

        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            liftRepositoryProvider.overrideWithValue(
              const EmptyLiftRepository(),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(activeWorkoutControllerProvider.notifier)
            .start(routine);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const ActiveWorkoutScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // User raises weight from 20.0 to 22.5.
        await tester.tap(find.byKey(const Key('stepper-weight-plus')));
        await tester.pumpAndSettle();
        expect(find.text('22.5'), findsOneWidget);

        // Tap Log set 1 -> fails offline.
        await tester.tap(find.widgetWithText(ElevatedButton, 'Log set 1'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Logging error'), findsNothing);
        expect(find.textContaining('ApiException'), findsNothing);
        _expectBannerHasReadableContrast(tester, offlineMsg);

        // ErrorBanner must be outside the SingleChildScrollView.
        final bannerInScroll = find.ancestor(
          of: find.byType(ErrorBanner),
          matching: find.byType(SingleChildScrollView),
        );
        expect(bannerInScroll, findsNothing);

        // Stepper value stayed at 22.5, set is not logged (Log set 1 still shown).
        expect(find.text('22.5'), findsOneWidget);
        expect(
          find.widgetWithText(ElevatedButton, 'Log set 1'),
          findsOneWidget,
        );
        expect(
          container
              .read(activeWorkoutControllerProvider)
              .value!
              .exercises
              .first
              .logged,
          isEmpty,
        );

        // Tap Try again in the ErrorBanner -> succeeds with same clientId and 22.5.
        final retryFinder = find.descendant(
          of: find.byType(ErrorBanner),
          matching: find.widgetWithText(TextButton, 'Try again'),
        );
        expect(retryFinder, findsOneWidget);
        expect(tester.getSize(retryFinder).height, greaterThanOrEqualTo(48.0));

        await tester.tap(retryFinder);
        await tester.pumpAndSettle();

        expect(loggedAttempts, hasLength(2));
        expect(loggedAttempts[0].clientId, loggedAttempts[1].clientId);
        expect(loggedAttempts[0].weightKg, 22.5);
        expect(loggedAttempts[1].weightKg, 22.5);
        expect(
          container
              .read(activeWorkoutControllerProvider)
              .value!
              .exercises
              .first
              .logged,
          hasLength(1),
        );
        expect(
          find.widgetWithText(ElevatedButton, 'Log set 2'),
          findsOneWidget,
        );

        container.read(activeWorkoutControllerProvider.notifier).skipRest();
        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'ActiveWorkoutScreen finish failure shows plain offline message without raw exception',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.5;
        addTearDown(() => tester.view.resetPhysicalSize());

        final workoutRepo = MockWorkoutRepository();
        final session = WorkoutSession(
          id: 'sess-1',
          routineId: 'r-1',
          startTime: DateTime.now().subtract(const Duration(minutes: 2)),
          status: 'in_progress',
          localDate: '2026-12-12',
        );
        const routine = Routine(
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
            ),
          ],
        );

        when(() => workoutRepo.active()).thenAnswer((_) async => null);
        when(
          () => workoutRepo.start(
            clientId: any(named: 'clientId'),
            routineId: 'r-1',
          ),
        ).thenAnswer((_) async => session);
        when(() => workoutRepo.previous('ex-1')).thenAnswer((_) async => null);
        when(
          () => workoutRepo.finish('sess-1'),
        ).thenThrow(const ApiException.offline());

        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(workoutRepo),
            liftRepositoryProvider.overrideWithValue(
              const EmptyLiftRepository(),
            ),
          ],
        );
        addTearDown(container.dispose);

        await container
            .read(activeWorkoutControllerProvider.notifier)
            .start(routine);

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const ActiveWorkoutScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Finish'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Finish workout'));
        await tester.pumpAndSettle();

        expect(find.textContaining('Failed to finish'), findsNothing);
        expect(find.text(offlineMsg), findsOneWidget);

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'WorkoutFeedbackScreen shows plain offline ErrorBanner on submit error',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.5;
        addTearDown(() => tester.view.resetPhysicalSize());

        final workoutRepo = MockWorkoutRepository();
        when(
          () => workoutRepo.submitFeedback(any(), any(), any()),
        ).thenThrow(const ApiException.offline());

        final finishResult = FinishResult(
          session: WorkoutSession(
            id: 'sess-1',
            startTime: DateTime.now().subtract(const Duration(minutes: 20)),
            status: 'completed',
            localDate: '2026-12-12',
          ),
          setsLogged: 5,
          durationMinutes: 20,
          muscleGroups: const [MuscleGroup.chest],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              workoutRepositoryProvider.overrideWithValue(workoutRepo),
              profileRepositoryProvider.overrideWithValue(
                FakeProfileRepository(),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: WorkoutFeedbackScreen(finishResult: finishResult),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final saveBtn = find.widgetWithText(
          ElevatedButton,
          'Save & Begin Recovery',
        );
        await tester.ensureVisible(saveBtn);
        await tester.tap(saveBtn);
        await tester.pumpAndSettle();

        _expectBannerHasReadableContrast(tester, offlineMsg);
      },
    );

    testWidgets(
      'MuscleRecoveryScreen shows plain offline ErrorBanner without raw error text',
      (tester) async {
        final workoutRepo = MockWorkoutRepository();
        when(
          () => workoutRepo.recovery(),
        ).thenThrow(const ApiException.offline());

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              workoutRepositoryProvider.overrideWithValue(workoutRepo),
              profileRepositoryProvider.overrideWithValue(
                FakeProfileRepository(),
              ),
            ],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
              home: const MuscleRecoveryScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.textContaining('Failed to load recovery'), findsNothing);
        _expectBannerHasReadableContrast(tester, offlineMsg);
      },
    );
  });
}
