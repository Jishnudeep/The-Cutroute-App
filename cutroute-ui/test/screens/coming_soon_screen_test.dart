import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/router/app_router.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/coming_soon_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import '../test_utils/fake_profile_repository.dart';
import '../test_utils/layout_harness.dart';

class _MockRoutineRepository extends Mock implements RoutineRepository {}

class _MockWorkoutRepository extends Mock implements WorkoutRepository {}

void main() {
  late _MockRoutineRepository routineRepo;
  late _MockWorkoutRepository workoutRepo;

  setUp(() {
    routineRepo = _MockRoutineRepository();
    workoutRepo = _MockWorkoutRepository();
    when(() => routineRepo.list()).thenAnswer((_) async => []);
    when(() => workoutRepo.calendar(any())).thenAnswer((_) async => []);
    when(() => workoutRepo.active()).thenAnswer((_) async => null);
  });

  Future<void> pumpAt(WidgetTester tester, String location) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
          routineRepositoryProvider.overrideWithValue(routineRepo),
          workoutRepositoryProvider.overrideWithValue(workoutRepo),
        ],
        child: MaterialApp.router(
          routerConfig: GoRouter(initialLocation: location, routes: appRoutes),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  // Strings that only the old sample-data screens drew.
  const sampleStrings = [
    'Alex',
    'kcal',
    'Calories Remaining',
    'Avocado',
    'Chicken',
    'Daily',
    'Total Steps',
    'Weekly Performance',
    'Intelligence',
    'Review Workout',
    'Review Meals',
    'Log session',
    'Record Activity',
    'Training Volume',
    'Obsidian',
    'elite',
  ];

  const routes = {
    '/nutrition': (index: 2, title: 'Nutrition', word: 'Nutrition tracking'),
    '/cardio': (index: 3, title: 'Cardio', word: 'Cardio tracking'),
    '/ai-reviews': (index: 4, title: 'AI Reviews', word: 'AI Reviews'),
  };

  for (final entry in routes.entries) {
    testWidgets(
      '${entry.key} shows a plain Coming soon page with the right tab selected',
      (tester) async {
        await pumpAt(tester, entry.key);

        expect(find.byType(ComingSoonScreen), findsOneWidget);
        expect(find.text('Coming soon'), findsOneWidget);
        expect(
          find.textContaining(entry.value.word, findRichText: true),
          findsWidgets,
        );
        expect(find.text('Go to Workouts'), findsOneWidget);

        final bar = tester.widget<BottomNavigationBar>(
          find.byType(BottomNavigationBar),
        );
        expect(bar.currentIndex, entry.value.index);

        final digits = RegExp(r'\d');
        for (final text in tester.widgetList<Text>(find.byType(Text))) {
          final value = text.data ?? text.textSpan?.toPlainText() ?? '';
          expect(digits.hasMatch(value), isFalse, reason: 'Number: "$value"');
          for (final sample in sampleStrings) {
            expect(
              value.toLowerCase().contains(sample.toLowerCase()),
              isFalse,
              reason: 'Old sample text "$sample" found in "$value"',
            );
          }
        }

        expectMinTapTarget(
          tester,
          find.ancestor(
            of: find.text('Go to Workouts'),
            matching: find.byType(InkWell),
          ),
        );

        await tester.tap(find.text('Go to Workouts'));
        await tester.pumpAndSettle();
        expect(find.byType(WorkoutsRoutinesScreen), findsOneWidget);
      },
    );
  }

  testWidgets('tapping the Nutrition tab from Home opens Coming soon', (
    tester,
  ) async {
    await pumpAt(tester, '/dashboard');

    await tester.tap(find.text('Nutrition'));
    await tester.pumpAndSettle();

    expect(find.byType(ComingSoonScreen), findsOneWidget);
    expect(find.text('Coming soon'), findsOneWidget);
  });

  group('layout at 360x640', () {
    for (final scale in [1.0, 1.3, 2.0]) {
      testWidgets('Coming soon holds at ${scale}x text', (tester) async {
        await pumpAtScale(
          tester,
          const ComingSoonScreen(
            title: 'Nutrition',
            message:
                'Nutrition tracking is coming soon. For now, Workouts is ready to use.',
            icon: Icons.restaurant,
            navIndex: 2,
          ),
          textScale: scale,
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        expectMinTapTarget(
          tester,
          find.ancestor(
            of: find.text('Go to Workouts'),
            matching: find.byType(InkWell),
          ),
        );
      });
    }
  });
}
