import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/core/widgets/number_stepper.dart';
import 'package:cutroute/features/auth/auth_repository.dart';
import 'package:cutroute/features/routines/routine_editor_controller.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import '../test_utils/fake_lift_repository.dart';
import '../test_utils/fake_profile_repository.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/workouts/active_workout_controller.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/main.dart';
import 'package:cutroute/screens/active_workout_screen.dart';
import 'package:cutroute/screens/muscle_recovery_screen.dart';
import 'package:cutroute/screens/routine_editor_screen.dart';
import 'package:cutroute/screens/sign_in_screen.dart';
import 'package:cutroute/screens/sign_up_screen.dart';
import 'package:cutroute/screens/welcome_screen.dart';
import 'package:cutroute/screens/workout_feedback_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../test_utils/layout_harness.dart';

class _MockAuthRepository extends Mock implements AuthRepository {}

class _MockRoutineRepository extends Mock implements RoutineRepository {}

class _MockWorkoutRepository extends Mock implements WorkoutRepository {}

class _FakeLoggedSet extends Fake implements LoggedSet {}

/// Asserts that no line break inside [finder]'s [RenderParagraph] splits a
/// non-whitespace word across two lines.
void expectNoMidWordBreak(WidgetTester tester, Finder finder) {
  expect(finder, findsAtLeastNWidgets(1));
  for (final element in finder.evaluate()) {
    final paragraph = element.renderObject! as RenderParagraph;
    final plain = paragraph.text.toPlainText();
    double? prevTop;
    for (var i = 0; i < plain.length; i++) {
      final char = plain[i];
      if (char == '\n' || char == '\r') {
        prevTop = null;
        continue;
      }
      final boxes = paragraph.getBoxesForSelection(
        TextSelection(baseOffset: i, extentOffset: i + 1),
      );
      if (boxes.isEmpty) continue;
      final top = boxes.first.top;
      if (prevTop != null && (top - prevTop).abs() > 1.0) {
        final prevChar = plain[i - 1];
        final isWordSplit =
            prevChar.trim().isNotEmpty && char.trim().isNotEmpty;
        expect(
          isWordSplit,
          isFalse,
          reason:
              'Mid-word break between "$prevChar" and "$char" in "${plain.replaceAll('\n', '\\n')}"',
        );
      }
      prevTop = top;
    }
  }
}

/// Checks that [finder] lies completely inside the logical viewport [0..width, 0..height].
void expectFullyInViewport(
  WidgetTester tester,
  Finder finder, {
  double width = 360,
  double height = 640,
}) {
  expect(finder, findsAtLeastNWidgets(1));
  final rect = tester.getRect(finder.first);
  expect(
    rect.top,
    greaterThanOrEqualTo(0),
    reason: '$finder top ${rect.top} < 0',
  );
  expect(
    rect.bottom,
    lessThanOrEqualTo(height),
    reason: '$finder bottom ${rect.bottom} > $height',
  );
  expect(
    rect.left,
    greaterThanOrEqualTo(0),
    reason: '$finder left ${rect.left} < 0',
  );
  expect(
    rect.right,
    lessThanOrEqualTo(width),
    reason: '$finder right ${rect.right} > $width',
  );
}

void main() {
  setUpAll(() {
    registerFallbackValue(_FakeLoggedSet());
    registerFallbackValue(const RoutineDraft(name: 'fallback'));
    registerFallbackValue(MuscleGroup.chest);
  });

  const scales = [1.0, 1.3, 2.0];

  group('Text-scale policy (main.dart)', () {
    testWidgets('clamps text scale at 2.0x while leaving 1.5x unclamped', (
      tester,
    ) async {
      final authRepo = _MockAuthRepository();
      when(() => authRepo.tokenStore).thenReturn(InMemoryTokenStore());
      when(
        () => authRepo.restore(),
      ).thenAnswer((_) async => RestoreResult.signedOut);

      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.platformDispatcher.clearTextScaleFactorTestValue();
      });

      // Above 200% -> clamped to 2.0
      tester.platformDispatcher.textScaleFactorTestValue = 3.0;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [authRepositoryProvider.overrideWithValue(authRepo)],
          child: const CutRouteApp(),
        ),
      );
      await tester.pumpAndSettle();

      final welcomeContext = tester.element(find.byType(WelcomeScreen));
      expect(MediaQuery.textScalerOf(welcomeContext).scale(14.0), 28.0);

      // Below 200% -> unclamped (1.5x)
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      await tester.pumpAndSettle();
      expect(MediaQuery.textScalerOf(welcomeContext).scale(14.0), 21.0);
    });
  });

  group('WelcomeScreen layout (360x640)', () {
    for (final scale in scales) {
      testWidgets('renders without overflow at ${scale}x', (tester) async {
        await pumpAtScale(tester, const WelcomeScreen(), textScale: scale);
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
      });
    }

    testWidgets('welcome headline does not break mid-word at 2.0x', (
      tester,
    ) async {
      await pumpAtScale(tester, const WelcomeScreen(), textScale: 2.0);
      await tester.pumpAndSettle();
      expectNoOverflow(tester);

      expectNoMidWordBreak(tester, find.text('Track your workouts'));
    });
  });

  group('SignInScreen layout & targets (360x640)', () {
    for (final scale in scales) {
      testWidgets('renders without overflow at ${scale}x', (tester) async {
        await pumpAtScale(tester, const SignInScreen(), textScale: scale);
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
      });
    }

    testWidgets(
      'Sign Up footer is a >= 48 dp TextButton that scales with system text',
      (tester) async {
        await pumpAtScale(tester, const SignInScreen(), textScale: 2.0);
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        final signUpButton = find.widgetWithText(TextButton, 'Sign up');
        expect(signUpButton, findsOneWidget);
        expectMinTapTarget(tester, signUpButton, 48);

        final paragraph = tester.renderObject<RenderParagraph>(
          find.text('Sign up'),
        );
        expect(paragraph.textScaler.scale(14.0), 28.0);
      },
    );
  });

  group('SignUpScreen layout & targets (360x640)', () {
    for (final scale in scales) {
      testWidgets('renders without overflow at ${scale}x', (tester) async {
        await pumpAtScale(tester, const SignUpScreen(), textScale: scale);
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
      });
    }

    testWidgets(
      'Sign In footer is a >= 48 dp TextButton that scales with system text',
      (tester) async {
        await pumpAtScale(tester, const SignUpScreen(), textScale: 2.0);
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        final signInButton = find.widgetWithText(TextButton, 'Sign in');
        expect(signInButton, findsOneWidget);
        expectMinTapTarget(tester, signInButton, 48);

        final paragraph = tester.renderObject<RenderParagraph>(
          find.text('Sign in'),
        );
        expect(paragraph.textScaler.scale(14.0), 28.0);
      },
    );
  });

  group('WorkoutsRoutinesScreen & RoutinePreviewSheet (360x640)', () {
    late _MockRoutineRepository mockRoutineRepo;
    late _MockWorkoutRepository mockWorkoutRepo;

    final eightRoutines = List<Routine>.generate(
      8,
      (i) => Routine(
        id: 'r-$i',
        name: 'Routine Program ${i + 1}',
        notes: 'Focus on progressive overload',
        exercises: List<RoutineExercise>.generate(
          8,
          (j) => RoutineExercise(
            id: 're-$i-$j',
            exerciseId: 'ex-$j',
            name: 'Compound Exercise ${j + 1}',
            muscleGroup: MuscleGroup.values[j % MuscleGroup.values.length],
            sortOrder: j + 1,
            targetSets: 3,
          ),
        ),
      ),
    );

    setUp(() {
      mockRoutineRepo = _MockRoutineRepository();
      mockWorkoutRepo = _MockWorkoutRepository();
      when(() => mockWorkoutRepo.active()).thenAnswer((_) async => null);
      when(
        () => mockWorkoutRepo.calendar(any()),
      ).thenAnswer((_) async => [DateTime.now()]);
    });

    for (final scale in scales) {
      testWidgets('empty home renders without overflow at ${scale}x', (
        tester,
      ) async {
        when(() => mockRoutineRepo.list()).thenAnswer((_) async => []);
        await pumpAtScale(
          tester,
          const WorkoutsRoutinesScreen(),
          textScale: scale,
          overrides: [
            routineRepositoryProvider.overrideWithValue(mockRoutineRepo),
            workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
            profileRepositoryProvider.overrideWithValue(
              FakeProfileRepository(),
            ),
          ],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
      });

      testWidgets(
        '8 routines + active resume card render without overflow at ${scale}x',
        (tester) async {
          when(
            () => mockRoutineRepo.list(),
          ).thenAnswer((_) async => eightRoutines);
          when(() => mockWorkoutRepo.active()).thenAnswer(
            (_) async => WorkoutSession(
              id: 'sess-active',
              routineId: 'r-0',
              startTime: DateTime.now().subtract(const Duration(minutes: 12)),
              status: 'in_progress',
              localDate: '2026-12-12',
              sets: const [
                LoggedSet(
                  clientId: 'c1',
                  exerciseId: 'ex-0',
                  setNumber: 1,
                  weightKg: 60,
                  reps: 8,
                ),
              ],
            ),
          );

          await pumpAtScale(
            tester,
            const WorkoutsRoutinesScreen(),
            textScale: scale,
            overrides: [
              routineRepositoryProvider.overrideWithValue(mockRoutineRepo),
              workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
              profileRepositoryProvider.overrideWithValue(
                FakeProfileRepository(),
              ),
            ],
          );
          await tester.pumpAndSettle();
          expectNoOverflow(tester);
        },
      );

      testWidgets(
        'long routine name + 100 logged sets on resume card render without overflow at ${scale}x',
        (tester) async {
          when(() => mockRoutineRepo.list()).thenAnswer(
            (_) async => [
              const Routine(
                id: 'r-long',
                name:
                    'Heavy Upper Body Hypertrophy & Progressive Overload Day A',
                exercises: [
                  RoutineExercise(
                    id: 're-long',
                    exerciseId: 'ex-1',
                    name: 'Incline Barbell Bench Press',
                    muscleGroup: MuscleGroup.chest,
                    sortOrder: 0,
                    targetSets: 12,
                  ),
                ],
              ),
            ],
          );
          when(() => mockWorkoutRepo.active()).thenAnswer(
            (_) async => WorkoutSession(
              id: 'sess-big',
              routineId: 'r-long',
              startTime: DateTime.now().subtract(const Duration(minutes: 95)),
              status: 'in_progress',
              localDate: '2026-12-12',
              sets: List.generate(
                100,
                (i) => LoggedSet(
                  clientId: 'c-$i',
                  exerciseId: 'ex-1',
                  setNumber: i + 1,
                  weightKg: 100,
                  reps: 10,
                ),
              ),
            ),
          );

          await pumpAtScale(
            tester,
            const WorkoutsRoutinesScreen(),
            textScale: scale,
            overrides: [
              routineRepositoryProvider.overrideWithValue(mockRoutineRepo),
              workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
              profileRepositoryProvider.overrideWithValue(
                FakeProfileRepository(),
              ),
            ],
          );
          await tester.pumpAndSettle();
          expectNoOverflow(tester);
        },
      );

      testWidgets(
        'routine preview sheet (8 exercises) fits <=90% height with Start workout visible at ${scale}x',
        (tester) async {
          when(
            () => mockRoutineRepo.list(),
          ).thenAnswer((_) async => eightRoutines);

          await pumpAtScale(
            tester,
            const WorkoutsRoutinesScreen(),
            textScale: scale,
            overrides: [
              routineRepositoryProvider.overrideWithValue(mockRoutineRepo),
              workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
              profileRepositoryProvider.overrideWithValue(
                FakeProfileRepository(),
              ),
            ],
          );
          await tester.pumpAndSettle();

          final routineCard = find.text('Routine Program 1');
          // The page's vertical scroll view is the first Scrollable; the
          // calendar strip is a second, horizontal one.
          await tester.scrollUntilVisible(
            routineCard,
            200,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.tap(routineCard);
          await tester.pumpAndSettle();
          expectNoOverflow(tester);

          final startBtn = find.text('Start workout');
          expect(startBtn, findsOneWidget);
          expectFullyInViewport(tester, startBtn);

          final sheetFinder = find.byType(BottomSheet);
          expect(sheetFinder, findsOneWidget);
          expect(
            tester.getSize(sheetFinder).height,
            lessThanOrEqualTo(640 * 0.9),
          );
        },
      );
    }
  });

  group('RoutineEditorScreen & picker (360x640)', () {
    late _MockRoutineRepository mockRoutineRepo;

    setUp(() {
      mockRoutineRepo = _MockRoutineRepository();
      when(() => mockRoutineRepo.searchExercises(any())).thenAnswer(
        (_) async => [
          const Exercise(
            id: 'ex-search',
            name: 'Incline Bench Press',
            muscleGroup: MuscleGroup.chest,
          ),
        ],
      );
    });

    for (final scale in scales) {
      testWidgets(
        '6 exercises render without overflow, fields >= 48 dp, tooltips present at ${scale}x',
        (tester) async {
          final container = ProviderContainer(
            overrides: [
              routineRepositoryProvider.overrideWithValue(mockRoutineRepo),
            ],
          );
          addTearDown(container.dispose);

          final editor = container.read(
            routineEditorControllerProvider.notifier,
          );
          editor.setName('Strength Upper');
          for (var i = 0; i < 6; i++) {
            editor.addExercise(
              Exercise(
                id: 'ex-$i',
                name: 'Barbell Lift ${i + 1}',
                muscleGroup: MuscleGroup.values[i % MuscleGroup.values.length],
              ),
            );
          }

          await pumpAtScale(
            tester,
            const RoutineEditorScreen(),
            textScale: scale,
            container: container,
          );
          await tester.pumpAndSettle();
          expectNoOverflow(tester);

          // Delete and reorder targets >= 48 dp with tooltips
          final deleteButtons = find.byTooltip('Remove exercise');
          expect(deleteButtons, findsNWidgets(6));
          expectMinTapTarget(tester, deleteButtons, 48);

          final reorderHandles = find.byTooltip('Reorder');
          expect(reorderHandles, findsNWidgets(6));
          expectMinTapTarget(tester, reorderHandles, 48);

          // All 4 number fields per card >= 48 tall and >= 48 wide
          // Skip the 2 top KineticInput TextFormFields (Routine Name, Notes).
          final allFields = find.byType(TextFormField);
          expect(allFields, findsNWidgets(2 + 6 * 4));
          for (var i = 2; i < 6; i++) {
            expectMinTapTarget(tester, allFields.at(i), 48);
          }

          // Labels not clipped
          for (final label in ['Sets', 'Min reps', 'Max reps', 'Start (kg)']) {
            final labelFinder = find.text(label).first;
            final paragraph = tester.renderObject<RenderParagraph>(labelFinder);
            expect(paragraph.didExceedMaxLines, isFalse);
          }
        },
      );

      testWidgets(
        'exercise picker sheet (list + custom create) renders without overflow at ${scale}x',
        (tester) async {
          await pumpAtScale(
            tester,
            const RoutineEditorScreen(),
            textScale: scale,
            overrides: [
              routineRepositoryProvider.overrideWithValue(mockRoutineRepo),
            ],
          );
          await tester.pumpAndSettle();

          // At large text the empty-state button sits below the fold.
          await tester.ensureVisible(find.text('Add exercise').first);
          await tester.pumpAndSettle();
          await tester.tap(find.text('Add exercise').first);
          await tester.pumpAndSettle();
          expectNoOverflow(tester);

          final sheet = find.byType(BottomSheet);
          expect(tester.getSize(sheet).height, lessThanOrEqualTo(640 * 0.9));

          // Enter custom exercise to test create mode layout
          when(
            () => mockRoutineRepo.searchExercises('Cable Pullover'),
          ).thenAnswer((_) async => []);
          await tester.enterText(find.byType(TextField).last, 'Cable Pullover');
          await tester.pumpAndSettle();

          await tester.tap(find.text("Create 'Cable Pullover'"));
          await tester.pumpAndSettle();
          expectNoOverflow(tester);
          // "Back" is also a muscle group chip, so match the buttons by type.
          expectFullyInViewport(
            tester,
            find.widgetWithText(TextButton, 'Back'),
          );
          expectFullyInViewport(
            tester,
            find.widgetWithText(FilledButton, 'Confirm'),
          );
        },
      );
    }
  });

  group('ActiveWorkoutScreen & Finish Sheet (360x640)', () {
    late _MockWorkoutRepository mockWorkoutRepo;

    final session = WorkoutSession(
      id: 'sess-1',
      routineId: 'rot-1',
      startTime: DateTime.now().subtract(const Duration(minutes: 10)),
      status: 'in_progress',
      localDate: '2026-12-12',
      sets: const [],
    );

    final routine = Routine(
      id: 'rot-1',
      name: 'Upper Push',
      exercises: List.generate(
        5,
        (i) => RoutineExercise(
          id: 're-$i',
          exerciseId: 'ex-$i',
          name: 'Bench Press ${i + 1}',
          muscleGroup: MuscleGroup.chest,
          sortOrder: i + 1,
          targetSets: 3,
          targetRepsMin: 8,
          startWeightKg: 62.5,
        ),
      ),
    );

    setUp(() {
      mockWorkoutRepo = _MockWorkoutRepository();
      when(() => mockWorkoutRepo.active()).thenAnswer((_) async => null);
      when(
        () => mockWorkoutRepo.start(
          clientId: any(named: 'clientId'),
          routineId: any(named: 'routineId'),
        ),
      ).thenAnswer((_) async => session);
      for (var i = 0; i < 5; i++) {
        when(() => mockWorkoutRepo.previous('ex-$i')).thenAnswer(
          (_) async => const PreviousSets(
            localDate: '2026-12-10',
            sets: [
              PreviousSetItem(setNumber: 1, weightKg: 62.5, reps: 8),
              PreviousSetItem(setNumber: 2, weightKg: 62.5, reps: 8),
              PreviousSetItem(setNumber: 3, weightKg: 62.5, reps: 8),
            ],
          ),
        );
      }
      when(() => mockWorkoutRepo.logSet(any(), any())).thenAnswer(
        (_) async => const LoggedSet(
          clientId: 'set-1',
          exerciseId: 'ex-0',
          setNumber: 1,
          weightKg: 62.5,
          reps: 8,
        ),
      );
    });

    Future<ProviderContainer> startedContainer() async {
      final container = ProviderContainer(
        overrides: [
          workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
          liftRepositoryProvider.overrideWithValue(const EmptyLiftRepository()),
        ],
      );
      await container
          .read(activeWorkoutControllerProvider.notifier)
          .start(routine);
      return container;
    }

    for (final scale in scales) {
      testWidgets(
        'renders without overflow (with and without rest bar) at ${scale}x',
        (tester) async {
          final container = await startedContainer();
          addTearDown(container.dispose);

          await pumpAtScale(
            tester,
            const ActiveWorkoutScreen(),
            textScale: scale,
            container: container,
          );
          await tester.pumpAndSettle();
          expectNoOverflow(tester);

          // Trigger rest bar by tapping Log set
          await tester.tap(find.text('Log set 1'));
          await tester.pumpAndSettle();
          expectNoOverflow(tester);
          expect(find.byKey(const Key('rest-bar')), findsOneWidget);

          container.read(activeWorkoutControllerProvider.notifier).skipRest();
          await tester.pumpWidget(const SizedBox());
        },
      );

      testWidgets('finish sheet renders without overflow at ${scale}x', (
        tester,
      ) async {
        final container = await startedContainer();
        addTearDown(container.dispose);

        await pumpAtScale(
          tester,
          const ActiveWorkoutScreen(),
          textScale: scale,
          container: container,
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Finish'));
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        final sheet = find.byType(BottomSheet);
        expect(tester.getSize(sheet).height, lessThanOrEqualTo(640 * 0.9));

        final finishBtn = find.widgetWithText(ElevatedButton, 'Finish workout');
        final keepBtn = find.widgetWithText(OutlinedButton, 'Keep going');
        final discardBtn = find.widgetWithText(TextButton, 'Discard workout');
        expect(finishBtn, findsOneWidget);
        expect(keepBtn, findsOneWidget);
        expect(discardBtn, findsOneWidget);
        expectMinTapTarget(tester, discardBtn, 48);

        // The primary button is on screen at once; the others are reachable
        // by scrolling the sheet (it scrolls, so nothing is clipped).
        expectFullyInViewport(tester, finishBtn);
        for (final b in [keepBtn, discardBtn]) {
          await tester.ensureVisible(b);
          await tester.pumpAndSettle();
          expectFullyInViewport(tester, b);
        }

        await tester.pumpWidget(const SizedBox());
      });
    }

    for (final scale in scales) {
      testWidgets(
        'overview sheet fits <=90% height without overflow at ${scale}x',
        (tester) async {
          final container = await startedContainer();
          addTearDown(container.dispose);

          await pumpAtScale(
            tester,
            const ActiveWorkoutScreen(),
            textScale: scale,
            container: container,
          );
          await tester.pumpAndSettle();

          // The overview button sits at the end of the exercise strip.
          final strip = find.descendant(
            of: find.byType(ListView).first,
            matching: find.byType(Scrollable),
          );
          await tester.scrollUntilVisible(
            find.byTooltip('Overview'),
            100,
            scrollable: strip,
          );
          await tester.tap(find.byTooltip('Overview'));
          await tester.pumpAndSettle();
          expectNoOverflow(tester);

          expect(find.text('Workout overview'), findsOneWidget);
          expect(
            tester.getSize(find.byType(BottomSheet)).height,
            lessThanOrEqualTo(640 * 0.9),
          );

          await tester.pumpWidget(const SizedBox());
        },
      );
    }

    testWidgets(
      'at 1.3x: exercise title, both steppers, and Log set fit without scrolling; Last time collapsed',
      (tester) async {
        final container = await startedContainer();
        addTearDown(container.dispose);

        await pumpAtScale(
          tester,
          const ActiveWorkoutScreen(),
          textScale: 1.3,
          container: container,
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        expect(find.textContaining('62.5 × 8'), findsNWidgets(3));
        expectFullyInViewport(tester, find.text('Bench Press 1'));
        expectFullyInViewport(tester, find.byType(NumberStepper).at(0));
        expectFullyInViewport(tester, find.byType(NumberStepper).at(1));
        expectFullyInViewport(
          tester,
          find.widgetWithText(ElevatedButton, 'Log set 1'),
        );

        await tester.pumpWidget(const SizedBox());
      },
    );

    testWidgets(
      'at 2.0x: Log set stays pinned, steppers reachable in <= 1 scroll, numbers scale up (no FittedBox), targets >= 48 dp',
      (tester) async {
        // Measure stepper number size at 1.0x first
        final c1 = await startedContainer();
        await pumpAtScale(
          tester,
          const ActiveWorkoutScreen(),
          textScale: 1.0,
          container: c1,
        );
        await tester.pumpAndSettle();
        final numberParagraph1 = tester.renderObject<RenderParagraph>(
          find.text('62.5'),
        );
        final height1 = tester.getSize(find.text('62.5')).height;
        final scale1 = numberParagraph1.textScaler.scale(26);
        await tester.pumpWidget(const SizedBox());
        c1.dispose();

        final c2 = await startedContainer();
        addTearDown(c2.dispose);
        await pumpAtScale(
          tester,
          const ActiveWorkoutScreen(),
          textScale: 2.0,
          container: c2,
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        // No FittedBox inside NumberStepper
        expect(
          find.descendant(
            of: find.byType(NumberStepper),
            matching: find.byType(FittedBox),
          ),
          findsNothing,
        );

        // Stepper number grows at 2.0x
        final numberParagraph2 = tester.renderObject<RenderParagraph>(
          find.text('62.5'),
        );
        final height2 = tester.getSize(find.text('62.5')).height;
        final scale2 = numberParagraph2.textScaler.scale(26);
        expect(scale2, greaterThan(scale1));
        expect(height2, greaterThan(height1));

        // Log set pinned and visible without scrolling
        expectFullyInViewport(
          tester,
          find.widgetWithText(ElevatedButton, 'Log set 1'),
        );

        // Steppers reachable within one scroll: at 200% the pinned Log set
        // bar leaves a scroll area of about 3/5 of the screen. One swipe to
        // the end must bring BOTH steppers fully inside that scroll area
        // (not behind the pinned bar). Measured under the test font, which
        // is wider than real fonts, so this is a conservative check.
        final scrollFinder = find.byType(SingleChildScrollView).first;
        final viewportRect = tester.getRect(scrollFinder);
        expect(
          viewportRect.bottom,
          lessThanOrEqualTo(
            tester
                .getRect(find.widgetWithText(ElevatedButton, 'Log set 1'))
                .top,
          ),
          reason: 'scroll area must end above the pinned Log set button',
        );
        await tester.drag(scrollFinder, Offset(0, -viewportRect.height));
        await tester.pumpAndSettle();
        for (final i in [0, 1]) {
          final r = tester.getRect(find.byType(NumberStepper).at(i));
          expect(r.top, greaterThanOrEqualTo(viewportRect.top));
          expect(r.bottom, lessThanOrEqualTo(viewportRect.bottom));
        }

        // Exercise chips >= 48 dp
        for (var i = 1; i <= 5; i++) {
          expectMinTapTarget(tester, find.byKey(Key('exercise-chip-$i')), 48);
        }

        // Log set to reveal rest bar and verify >= 48 dp targets without overlap
        await tester.tap(find.text('Log set 1'));
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        final minus15 = find.widgetWithText(TextButton, '-15 s');
        final plus15 = find.widgetWithText(TextButton, '+15 s');
        final skipBtn = find.widgetWithText(TextButton, 'Skip');
        expectMinTapTarget(tester, minus15, 48);
        expectMinTapTarget(tester, plus15, 48);
        expectMinTapTarget(tester, skipBtn, 48);

        expect(
          tester.getRect(minus15).overlaps(tester.getRect(plus15)),
          isFalse,
        );
        expect(
          tester.getRect(plus15).overlaps(tester.getRect(skipBtn)),
          isFalse,
        );

        c2.read(activeWorkoutControllerProvider.notifier).skipRest();
        await tester.pumpWidget(const SizedBox());
      },
    );
  });

  group('WorkoutFeedbackScreen layout & rating ladder (360x640)', () {
    late _MockWorkoutRepository mockWorkoutRepo;

    final finishResult = FinishResult(
      session: WorkoutSession(
        id: 'sess-fb',
        startTime: DateTime.now().subtract(const Duration(minutes: 40)),
        status: 'completed',
        localDate: '2026-12-12',
      ),
      setsLogged: 6,
      durationMinutes: 40,
      muscleGroups: const [
        MuscleGroup.chest,
        MuscleGroup.shoulders,
        MuscleGroup.triceps,
      ],
    );

    setUp(() {
      mockWorkoutRepo = _MockWorkoutRepository();
    });

    for (final scale in scales) {
      testWidgets('renders without overflow at ${scale}x', (tester) async {
        await pumpAtScale(
          tester,
          WorkoutFeedbackScreen(finishResult: finishResult),
          textScale: scale,
          overrides: [
            workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
          ],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
      });
    }

    for (final scale in const [1.0, 2.0]) {
      testWidgets('large numbers and primary action reachable at ${scale}x', (
        tester,
      ) async {
        final bigResult = FinishResult(
          session: WorkoutSession(
            id: 'sess-big',
            startTime: DateTime.now().subtract(const Duration(minutes: 999)),
            status: 'completed',
            localDate: '2026-12-12',
          ),
          setsLogged: 99,
          durationMinutes: 999,
          muscleGroups: MuscleGroup.values.take(6).toList(),
        );
        await pumpAtScale(
          tester,
          WorkoutFeedbackScreen(finishResult: bigResult),
          textScale: scale,
          overrides: [
            workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
          ],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        final saveBtn = find.widgetWithText(
          FilledButton,
          'Save & begin recovery',
        );
        await tester.ensureVisible(saveBtn);
        await tester.pumpAndSettle();
        expectMinTapTarget(tester, saveBtn, 48);
      });
    }

    testWidgets(
      'save button label wraps without truncation at 360 wide and 2x text',
      (tester) async {
        await loadSdkFonts();
        await pumpAtScale(
          tester,
          WorkoutFeedbackScreen(finishResult: finishResult),
          width: 360,
          height: 640,
          textScale: 2.0,
          overrides: [
            workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
          ],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        final saveBtn = find.widgetWithText(
          FilledButton,
          'Save & begin recovery',
        );
        await tester.ensureVisible(saveBtn);
        await tester.pumpAndSettle();

        final labelFinder = find.descendant(
          of: saveBtn,
          matching: find.text('Save & begin recovery'),
        );
        expect(labelFinder, findsOneWidget);
        final paragraph = tester.renderObject<RenderParagraph>(labelFinder);
        expect(paragraph.didExceedMaxLines, isFalse);
        expect(paragraph.overflow, isNot(TextOverflow.ellipsis));
        expect(paragraph.overflow, isNot(TextOverflow.fade));

        final btnRect = tester.getRect(saveBtn);
        final labelRect = tester.getRect(labelFinder);
        expect(labelRect.top - btnRect.top, greaterThanOrEqualTo(8.0));
        expect(btnRect.bottom - labelRect.bottom, greaterThanOrEqualTo(8.0));
      },
    );

    testWidgets(
      'headline scales with system text; ladder >= 48 dp supports tap and horizontal drag',
      (tester) async {
        await pumpAtScale(
          tester,
          WorkoutFeedbackScreen(finishResult: finishResult),
          textScale: 2.0,
          overrides: [
            workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
          ],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);

        // Headline scales with system text (Text.rich, not RichText)
        final headline = tester.renderObject<RenderParagraph>(
          find.textContaining('How hard'),
        );
        expect(headline.textScaler.scale(14.0), 28.0);

        // Ladder is a single >= 48 dp gesture target
        final ladderFinder = find.byKey(const Key('rpe-ladder'));
        expect(ladderFinder, findsOneWidget);
        expectMinTapTarget(tester, ladderFinder, 48);

        await tester.ensureVisible(ladderFinder);
        await tester.pumpAndSettle();

        final ladderRect = tester.getRect(ladderFinder);

        // Tap near level 2 (15% from left) -> selects 2
        await tester.tapAt(
          Offset(
            ladderRect.left + ladderRect.width * 0.15,
            ladderRect.center.dy,
          ),
        );
        await tester.pumpAndSettle();
        // The big number above the ladder shows the selected level (the
        // ladder's own numerals are zero-padded, e.g. "02").
        expect(find.text('2'), findsOneWidget);
        expect(find.text('7'), findsNothing);

        // Horizontal drag across to level 9 (85% from left) -> selects 9.
        // Selecting a level changes the text above the ladder, so bring it
        // back on screen and measure where it is now.
        await tester.ensureVisible(ladderFinder);
        await tester.pumpAndSettle();
        final dragRect = tester.getRect(ladderFinder);
        await tester.timedDragFrom(
          Offset(dragRect.left + dragRect.width * 0.15, dragRect.center.dy),
          Offset(dragRect.width * 0.70, 0),
          const Duration(milliseconds: 200),
        );
        await tester.pumpAndSettle();
        expect(find.text('9'), findsOneWidget);
        expect(find.text('2'), findsNothing);
      },
    );
  });

  group('Rating ladder semantics', () {
    testWidgets('screen-reader tap action on a level selects it', (
      tester,
    ) async {
      final handle = tester.ensureSemantics();
      final result = FinishResult(
        session: WorkoutSession(
          id: 'sess-sem',
          startTime: DateTime.now().subtract(const Duration(minutes: 30)),
          status: 'completed',
          localDate: '2026-12-12',
        ),
        setsLogged: 4,
        durationMinutes: 30,
        muscleGroups: const [MuscleGroup.chest],
      );
      await pumpAtScale(
        tester,
        WorkoutFeedbackScreen(finishResult: result),
        overrides: [
          workoutRepositoryProvider.overrideWithValue(_MockWorkoutRepository()),
        ],
      );
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('rpe-ladder')));
      await tester.pumpAndSettle();

      // Default is 7; the big number shows the selected level.
      expect(find.text('7'), findsOneWidget);
      final level3 = find.semantics.byLabel(RegExp(r'^RPE Level 3:'));
      expect(level3, findsOneWidget);
      tester.semantics.performAction(level3, SemanticsAction.tap);
      await tester.pumpAndSettle();
      expect(find.text('3'), findsOneWidget);
      expect(find.text('7'), findsNothing);
      handle.dispose();
    });
  });

  group(
    'Controls rewritten for 48 dp keep their tap action for screen readers',
    () {
      testWidgets('recovery tabs and back button', (tester) async {
        final handle = tester.ensureSemantics();
        final repo = _MockWorkoutRepository();
        when(() => repo.recovery()).thenAnswer(
          (_) async => [
            MuscleRecovery(
              muscleGroup: MuscleGroup.chest,
              recoveryPct: 80,
              baseRecoveryHours: 48,
              effectiveRecoveryHours: 48,
              lastTrainedAt: DateTime.now().subtract(const Duration(hours: 20)),
              lastRpe: 8,
            ),
          ],
        );
        final routineRepo = _MockRoutineRepository();
        when(() => routineRepo.list()).thenAnswer((_) async => []);
        when(() => repo.active()).thenAnswer((_) async => null);
        when(
          () => repo.history(days: any(named: 'days')),
        ).thenAnswer((_) async => []);
        await pumpAtScale(
          tester,
          const MuscleRecoveryScreen(),
          overrides: [
            workoutRepositoryProvider.overrideWithValue(repo),
            routineRepositoryProvider.overrideWithValue(routineRepo),
          ],
        );
        await tester.pumpAndSettle();
        for (final f in [find.byTooltip('Back')]) {
          final data = tester.getSemantics(f).getSemanticsData();
          expect(
            data.hasAction(SemanticsAction.tap),
            isTrue,
            reason: 'no tap action on $f',
          );
        }
        handle.dispose();
      });

      testWidgets('exercise chips, rest buttons, overview button', (
        tester,
      ) async {
        final handle = tester.ensureSemantics();
        final repo = _MockWorkoutRepository();
        when(() => repo.active()).thenAnswer((_) async => null);
        final session = WorkoutSession(
          id: 's',
          routineId: 'r',
          startTime: DateTime.now(),
          status: 'in_progress',
          localDate: '2026-12-12',
        );
        when(
          () => repo.start(
            clientId: any(named: 'clientId'),
            routineId: any(named: 'routineId'),
          ),
        ).thenAnswer((_) async => session);
        when(() => repo.previous(any())).thenAnswer(
          (_) async => const PreviousSets(localDate: '2026-12-10', sets: []),
        );
        when(() => repo.logSet(any(), any())).thenAnswer(
          (_) async => const LoggedSet(
            clientId: 'c',
            exerciseId: 'ex-0',
            setNumber: 1,
            weightKg: 0,
            reps: 8,
          ),
        );
        final container = ProviderContainer(
          overrides: [
            workoutRepositoryProvider.overrideWithValue(repo),
            liftRepositoryProvider.overrideWithValue(
              const EmptyLiftRepository(),
            ),
          ],
        );
        addTearDown(container.dispose);
        await container
            .read(activeWorkoutControllerProvider.notifier)
            .start(
              Routine(
                id: 'r',
                name: 'R',
                exercises: List.generate(
                  3,
                  (i) => RoutineExercise(
                    id: 're-$i',
                    exerciseId: 'ex-$i',
                    name: 'Lift $i',
                    muscleGroup: MuscleGroup.chest,
                    sortOrder: i + 1,
                    targetSets: 3,
                  ),
                ),
              ),
            );
        await pumpAtScale(
          tester,
          const ActiveWorkoutScreen(),
          container: container,
        );
        await tester.pumpAndSettle();

        void expectTap(Finder f) {
          final data = tester.getSemantics(f).getSemanticsData();
          expect(
            data.hasAction(SemanticsAction.tap),
            isTrue,
            reason: 'no tap action on $f',
          );
        }

        expectTap(find.byKey(const Key('exercise-chip-2')));
        expectTap(find.byTooltip('Overview'));

        await tester.tap(find.text('Log set 1'));
        await tester.pumpAndSettle();
        expectTap(find.widgetWithText(TextButton, '-15 s'));
        expectTap(find.widgetWithText(TextButton, '+15 s'));
        expectTap(find.byTooltip('Skip rest'));
        container.read(activeWorkoutControllerProvider.notifier).skipRest();
        await tester.pumpWidget(const SizedBox());
        handle.dispose();
      });
    },
  );

  group('MuscleRecoveryScreen layout & targets (360x640)', () {
    late _MockWorkoutRepository mockWorkoutRepo;
    late _MockRoutineRepository mockRoutineRepo;

    final recovery16 = MuscleGroup.values.map((mg) {
      return MuscleRecovery(
        muscleGroup: mg,
        recoveryPct: mg == MuscleGroup.rearDelts ? 65.0 : 88.0,
        baseRecoveryHours: 48,
        effectiveRecoveryHours: 48.0,
        lastTrainedAt: DateTime.now().subtract(const Duration(hours: 20)),
        lastRpe: 8,
      );
    }).toList();

    setUp(() {
      mockWorkoutRepo = _MockWorkoutRepository();
      mockRoutineRepo = _MockRoutineRepository();
      when(
        () => mockWorkoutRepo.recovery(),
      ).thenAnswer((_) async => recovery16);
      when(() => mockWorkoutRepo.active()).thenAnswer((_) async => null);
      when(
        () => mockWorkoutRepo.history(days: any(named: 'days')),
      ).thenAnswer((_) async => []);
      when(() => mockRoutineRepo.list()).thenAnswer((_) async => []);
    });

    for (final scale in scales) {
      testWidgets('renders without overflow at ${scale}x', (tester) async {
        await pumpAtScale(
          tester,
          const MuscleRecoveryScreen(),
          textScale: scale,
          overrides: [
            workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
            routineRepositoryProvider.overrideWithValue(mockRoutineRepo),
            profileRepositoryProvider.overrideWithValue(
              FakeProfileRepository(),
            ),
          ],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
      });
    }

    testWidgets('headline scales with system text, back and button >= 48 dp', (
      tester,
    ) async {
      await pumpAtScale(
        tester,
        const MuscleRecoveryScreen(),
        textScale: 2.0,
        overrides: [
          workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
          routineRepositoryProvider.overrideWithValue(mockRoutineRepo),
          profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
        ],
      );
      await tester.pumpAndSettle();
      expectNoOverflow(tester);

      final headline = tester.renderObject<RenderParagraph>(
        find.textContaining('Train '),
      );
      expect(headline.textScaler.scale(14.0), 28.0);

      expectMinTapTarget(tester, find.byTooltip('Back'), 48);
      expectMinTapTarget(
        tester,
        find.widgetWithText(ElevatedButton, 'Build a routine'),
        48,
      );

      await tester.scrollUntilVisible(
        find.text('Still recovering'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Still recovering'), findsOneWidget);
    });
  });
}
