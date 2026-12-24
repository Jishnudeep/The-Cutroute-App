import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/features/auth/auth_repository.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import '../test_utils/fake_lift_repository.dart';
import '../test_utils/fake_profile_repository.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/main.dart';
import 'package:cutroute/screens/active_workout_screen.dart';
import 'package:cutroute/screens/routine_editor_screen.dart';
import 'package:cutroute/screens/sign_in_screen.dart';
import 'package:cutroute/screens/sign_up_screen.dart';
import 'package:cutroute/screens/welcome_screen.dart';
import 'package:cutroute/screens/workout_feedback_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';

class _MockWorkoutRepo extends Mock implements WorkoutRepository {}

class _MockRoutineRepo extends Mock implements RoutineRepository {}

class _FakeLoggedSet extends Fake implements LoggedSet {}

class _SignedOutAuth implements AuthRepository {
  @override
  TokenStore get tokenStore => InMemoryTokenStore();
  @override
  Future<RestoreResult> restore() async => RestoreResult.signedOut;
  @override
  Future<void> signIn(String email, String password) async {}
  @override
  Future<void> signOut() async {}
  @override
  Future<AuthResult> signUp(String email, String password) async =>
      const SignedUp(userId: 'u', email: 'a@example.com');
}

const _routine = Routine(
  id: 'r1',
  name: 'Push Day',
  exercises: [
    RoutineExercise(
      id: 're1',
      exerciseId: 'ex1',
      name: 'Bench Press',
      muscleGroup: MuscleGroup.chest,
      sortOrder: 1,
      targetSets: 3,
      targetRepsMin: 8,
      startWeightKg: 40,
    ),
  ],
);

void main() {
  setUpAll(() => registerFallbackValue(_FakeLoggedSet()));

  late _MockWorkoutRepo workoutRepo;
  late _MockRoutineRepo routineRepo;
  late WorkoutSession session;
  late bool sessionOpen;

  setUp(() {
    workoutRepo = _MockWorkoutRepo();
    routineRepo = _MockRoutineRepo();
    session = WorkoutSession(
      id: 's1',
      routineId: 'r1',
      startTime: DateTime.now().subtract(const Duration(minutes: 3)),
      status: 'in_progress',
      localDate: '2026-12-12',
    );
    sessionOpen = false;
    when(() => routineRepo.list()).thenAnswer((_) async => [_routine]);
    when(() => workoutRepo.calendar(any())).thenAnswer((_) async => []);
    when(() => workoutRepo.previous(any())).thenAnswer((_) async => null);
    when(
      () => workoutRepo.active(),
    ).thenAnswer((_) async => sessionOpen ? session : null);
    when(
      () => workoutRepo.start(
        clientId: any(named: 'clientId'),
        routineId: any(named: 'routineId'),
      ),
    ).thenAnswer((_) async {
      sessionOpen = true;
      return session;
    });
    when(() => workoutRepo.logSet(any(), any())).thenAnswer(
      (_) async => const LoggedSet(
        clientId: 'c',
        exerciseId: 'ex1',
        setNumber: 1,
        weightKg: 40,
        reps: 8,
      ),
    );
    when(() => workoutRepo.finish('s1')).thenAnswer((_) async {
      sessionOpen = false;
      return FinishResult(
        session: session,
        setsLogged: 1,
        durationMinutes: 5,
        muscleGroups: const [MuscleGroup.chest],
      );
    });
  });

  /// The real routes, opened on Workouts as if signed in.
  Future<GoRouter> pumpSignedIn(WidgetTester tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    final router = GoRouter(initialLocation: '/workouts', routes: appRoutes);
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          workoutRepositoryProvider.overrideWithValue(workoutRepo),
          routineRepositoryProvider.overrideWithValue(routineRepo),
          liftRepositoryProvider.overrideWithValue(const EmptyLiftRepository()),
          profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );
    await tester.pumpAndSettle();
    return router;
  }

  Future<void> startPushDay(WidgetTester tester) async {
    await tester.tap(find.text('Push Day'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start workout'));
    await tester.pumpAndSettle();
    expect(find.byType(ActiveWorkoutScreen), findsOneWidget);
  }

  Future<void> systemBack(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
  }

  group('drill-in screens return to where you came from', () {
    testWidgets('Workouts to the routine editor and back', (tester) async {
      await pumpSignedIn(tester);
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(find.byType(RoutineEditorScreen), findsOneWidget);

      await systemBack(tester);

      expect(find.byType(RoutineEditorScreen), findsNothing);
      expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
    });

    testWidgets('Workouts to recovery and back', (tester) async {
      when(() => workoutRepo.recovery()).thenAnswer((_) async => []);
      await pumpSignedIn(tester);
      await tester.tap(find.text('Recovery'));
      await tester.pumpAndSettle();

      await systemBack(tester);

      expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
    });
  });

  group('active workout', () {
    testWidgets('back asks, and Stay keeps the workout on screen', (
      tester,
    ) async {
      await pumpSignedIn(tester);
      await startPushDay(tester);

      await systemBack(tester);

      expect(find.text('Leave this workout?'), findsOneWidget);
      expect(
        find.text('It stays open and you can resume it from Workouts.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Stay'));
      await tester.pumpAndSettle();

      expect(find.byType(ActiveWorkoutScreen), findsOneWidget);
      expect(find.text('Leave this workout?'), findsNothing);
    });

    testWidgets('Leave goes to Workouts and the workout can be resumed', (
      tester,
    ) async {
      await pumpSignedIn(tester);
      await startPushDay(tester);

      await systemBack(tester);
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();

      expect(find.byType(ActiveWorkoutScreen), findsNothing);
      expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
      expect(find.text('Resume workout'), findsOneWidget);
      verifyNever(() => workoutRepo.discard(any()));
      verifyNever(() => workoutRepo.finish(any()));
    });
  });

  group('rating screen', () {
    testWidgets('back from the rating screen goes to Workouts', (tester) async {
      await pumpSignedIn(tester);
      await startPushDay(tester);
      await tester.tap(find.text('Log set 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finish workout'));
      await tester.pumpAndSettle();
      expect(find.byType(WorkoutFeedbackScreen), findsOneWidget);

      await systemBack(tester);

      expect(find.byType(WorkoutFeedbackScreen), findsNothing);
      expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
    });
  });

  group('signed out screens', () {
    Future<void> pumpWelcome(WidgetTester tester) async {
      tester.view.physicalSize = const Size(800, 1600);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_SignedOutAuth()),
          ],
          child: const CutRouteApp(),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(WelcomeScreen), findsOneWidget);
    }

    testWidgets('back from sign-up returns to the welcome screen', (
      tester,
    ) async {
      await pumpWelcome(tester);
      await tester.tap(find.text('Get started'));
      await tester.pumpAndSettle();
      expect(find.byType(SignUpScreen), findsOneWidget);

      await systemBack(tester);

      expect(find.byType(WelcomeScreen), findsOneWidget);
    });

    testWidgets('back from sign-in returns to the welcome screen', (
      tester,
    ) async {
      await pumpWelcome(tester);
      await tester.tap(find.text('Sign in'));
      await tester.pumpAndSettle();
      expect(find.byType(SignInScreen), findsOneWidget);

      await systemBack(tester);

      expect(find.byType(WelcomeScreen), findsOneWidget);
    });

    testWidgets(
      'switching from sign-in to sign-up keeps the welcome screen below',
      (tester) async {
        await pumpWelcome(tester);
        await tester.tap(find.text('Sign in'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(TextButton, 'Sign up'));
        await tester.pumpAndSettle();
        expect(find.byType(SignUpScreen), findsOneWidget);

        await systemBack(tester);

        expect(find.byType(WelcomeScreen), findsOneWidget);
      },
    );
  });

  test('predictive back is turned on in the Android manifest', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(manifest, contains('android:enableOnBackInvokedCallback="true"'));
  });
}
