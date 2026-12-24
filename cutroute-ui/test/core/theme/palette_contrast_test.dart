import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/widgets/kinetic_bottom_nav.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/screens/welcome_screen.dart';
import 'package:cutroute/screens/workout_feedback_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../test_utils/fake_profile_repository.dart';
import '../../test_utils/wcag_contrast.dart';

class _MockRoutineRepository extends Mock implements RoutineRepository {}

class _MockWorkoutRepository extends Mock implements WorkoutRepository {}

class _ContrastCase {
  final String name;
  final Color foreground;
  final Color background;
  final double minRatio;

  const _ContrastCase(
    this.name,
    this.foreground,
    this.background,
    this.minRatio,
  );
}

Color _compositeOver(Color fg, Color bg) {
  return Color.alphaBlend(fg, bg);
}

void main() {
  const cases = <_ContrastCase>[
    _ContrastCase(
      'text on background',
      OrangeColors.text,
      OrangeColors.background,
      4.5,
    ),
    _ContrastCase('text on card', OrangeColors.text, OrangeColors.card, 4.5),
    _ContrastCase(
      'text on raised',
      OrangeColors.text,
      OrangeColors.raised,
      4.5,
    ),
    _ContrastCase(
      'text on navBar',
      OrangeColors.text,
      OrangeColors.navBar,
      4.5,
    ),
    _ContrastCase(
      'textSecondary on background',
      OrangeColors.textSecondary,
      OrangeColors.background,
      4.5,
    ),
    _ContrastCase(
      'textSecondary on card',
      OrangeColors.textSecondary,
      OrangeColors.card,
      4.5,
    ),
    _ContrastCase(
      'textSecondary on raised',
      OrangeColors.textSecondary,
      OrangeColors.raised,
      4.5,
    ),
    _ContrastCase(
      'textSecondary on navBar',
      OrangeColors.textSecondary,
      OrangeColors.navBar,
      4.5,
    ),
    _ContrastCase(
      'accent on background',
      OrangeColors.accent,
      OrangeColors.background,
      4.5,
    ),
    _ContrastCase(
      'accent on card',
      OrangeColors.accent,
      OrangeColors.card,
      4.5,
    ),
    _ContrastCase(
      'accent on raised',
      OrangeColors.accent,
      OrangeColors.raised,
      4.5,
    ),
    _ContrastCase(
      'accent on navBar',
      OrangeColors.accent,
      OrangeColors.navBar,
      4.5,
    ),
    _ContrastCase(
      'onAccent on accent',
      OrangeColors.onAccent,
      OrangeColors.accent,
      4.5,
    ),
    _ContrastCase(
      'error on background',
      OrangeColors.error,
      OrangeColors.background,
      4.5,
    ),
    _ContrastCase('error on card', OrangeColors.error, OrangeColors.card, 4.5),
    _ContrastCase(
      'error on raised',
      OrangeColors.error,
      OrangeColors.raised,
      4.5,
    ),
    _ContrastCase(
      'error on errorContainer',
      OrangeColors.error,
      OrangeColors.errorContainer,
      4.5,
    ),
    _ContrastCase(
      'onError on error',
      OrangeColors.onError,
      OrangeColors.error,
      4.5,
    ),
    _ContrastCase(
      'outline on background',
      OrangeColors.outline,
      OrangeColors.background,
      3.0,
    ),
    _ContrastCase(
      'outline on card',
      OrangeColors.outline,
      OrangeColors.card,
      3.0,
    ),
    _ContrastCase(
      'outline on raised',
      OrangeColors.outline,
      OrangeColors.raised,
      3.0,
    ),
  ];

  group('Palette contrast table', () {
    for (final c in cases) {
      test('${c.name} >= ${c.minRatio}:1', () {
        final measured = contrastRatio(c.foreground, c.background);
        expect(
          measured,
          greaterThanOrEqualTo(c.minRatio),
          reason: '${c.name} measured ${measured.toStringAsFixed(2)}:1',
        );
      });
    }
  });

  group('Screen widget color contrast', () {
    testWidgets('WelcomeScreen logo icon meets >=3.0:1 on solid accent', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: OrangeTheme.data,
            home: const WelcomeScreen(),
          ),
        ),
      );

      final iconFinder = find.byIcon(Icons.route_outlined);
      final icon = tester.widget<Icon>(iconFinder);
      final container = tester.widget<Container>(
        find.ancestor(of: iconFinder, matching: find.byType(Container)).first,
      );
      final bg = (container.decoration! as BoxDecoration).color!;
      expect(bg, OrangeColors.accent);
      expect(contrastRatio(icon.color!, bg), greaterThanOrEqualTo(3.0));
    });

    testWidgets(
      'WorkoutsRoutinesScreen empty Add new routine button meets >=4.5:1',
      (tester) async {
        final mockRoutineRepo = _MockRoutineRepository();
        final mockWorkoutRepo = _MockWorkoutRepository();
        when(() => mockRoutineRepo.list()).thenAnswer((_) async => []);
        when(() => mockWorkoutRepo.active()).thenAnswer((_) async => null);
        when(() => mockWorkoutRepo.calendar(any())).thenAnswer((_) async => []);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              routineRepositoryProvider.overrideWithValue(mockRoutineRepo),
              workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
              profileRepositoryProvider.overrideWithValue(
                FakeProfileRepository(),
              ),
            ],
            child: MaterialApp(
              theme: OrangeTheme.data,
              home: const WorkoutsRoutinesScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final label = tester.widget<Text>(find.text('Add new routine'));
        final material = tester.widget<Material>(
          find
              .ancestor(
                of: find.text('Add new routine'),
                matching: find.byType(Material),
              )
              .first,
        );
        expect(
          contrastRatio(label.style!.color!, material.color!),
          greaterThanOrEqualTo(4.5),
        );
      },
    );

    testWidgets(
      'WorkoutFeedbackScreen RPE numerals, drag hint, Save CTA, and zero-sets Discard meet contrast',
      (tester) async {
        tester.view.physicalSize = const Size(1080, 2400);
        tester.view.devicePixelRatio = 2.5;
        addTearDown(() => tester.view.resetPhysicalSize());

        final mockWorkoutRepo = _MockWorkoutRepository();
        FinishResult makeResult(int sets) => FinishResult(
          session: WorkoutSession(
            id: 's1',
            startTime: DateTime.now().subtract(const Duration(minutes: 20)),
            status: 'completed',
            localDate: '2026-12-12',
          ),
          setsLogged: sets,
          durationMinutes: 20,
          muscleGroups: const [MuscleGroup.chest],
        );

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
            ],
            child: MaterialApp(
              theme: OrangeTheme.data,
              home: WorkoutFeedbackScreen(finishResult: makeResult(3)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final rpe01 = tester.widget<Text>(find.text('01'));
        expect(
          contrastRatio(rpe01.style!.color!, OrangeColors.background),
          greaterThanOrEqualTo(4.5),
        );

        final dragHint = tester.widget<Text>(find.text('drag or tap'));
        final effectiveDragColor = _compositeOver(
          dragHint.style!.color!,
          OrangeColors.background,
        );
        expect(
          contrastRatio(effectiveDragColor, OrangeColors.background),
          greaterThanOrEqualTo(4.5),
        );

        final saveBtnFinder = find.widgetWithText(
          FilledButton,
          'Save & begin recovery',
        );
        final saveBtn = tester.widget<FilledButton>(saveBtnFinder);
        final themeStyle = OrangeTheme.data.filledButtonTheme.style!;
        final saveBg =
            (saveBtn.style?.backgroundColor ?? themeStyle.backgroundColor)!
                .resolve({})!;
        final saveFg =
            (saveBtn.style?.foregroundColor ?? themeStyle.foregroundColor)!
                .resolve({})!;
        expect(contrastRatio(saveFg, saveBg), greaterThanOrEqualTo(4.5));

        // Zero-sets Discard workout button
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
            ],
            child: MaterialApp(
              theme: OrangeTheme.data,
              home: WorkoutFeedbackScreen(finishResult: makeResult(0)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final discardBtn = tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Discard workout'),
        );
        final discardBg = discardBtn.style!.backgroundColor!.resolve({})!;
        final discardFg = discardBtn.style!.foregroundColor!.resolve({})!;
        expect(contrastRatio(discardFg, discardBg), greaterThanOrEqualTo(4.5));
      },
    );

    testWidgets(
      'KineticBottomNav meets >=4.5:1 text and >=3.0:1 pill icon contrast',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: OrangeTheme.data,
            home: const Scaffold(
              bottomNavigationBar: KineticBottomNav(currentIndex: 1),
            ),
          ),
        );

        final navBar = tester.widget<BottomNavigationBar>(
          find.byType(BottomNavigationBar),
        );
        final selectedColor = navBar.selectedItemColor!;
        final unselectedColor = navBar.unselectedItemColor!;
        expect(selectedColor, equals(OrangeColors.text));
        expect(unselectedColor, equals(OrangeColors.textSecondary));
        expect(selectedColor, isNot(equals(unselectedColor)));

        final selectedWeight = navBar.selectedLabelStyle?.fontWeight;
        final unselectedWeight = navBar.unselectedLabelStyle?.fontWeight;
        expect(selectedWeight, isNotNull);
        expect(unselectedWeight, isNotNull);
        expect(selectedWeight!.value, greaterThan(unselectedWeight!.value));

        expect(
          contrastRatio(OrangeColors.text, OrangeColors.navBar),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrastRatio(OrangeColors.textSecondary, OrangeColors.navBar),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrastRatio(OrangeColors.accent, OrangeColors.raised),
          greaterThanOrEqualTo(4.5),
        );
      },
    );
  });
}
