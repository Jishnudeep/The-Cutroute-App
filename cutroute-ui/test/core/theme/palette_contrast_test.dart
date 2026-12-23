import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/core/theme/colors.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/theme/theme.dart';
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
  final navSurface = _compositeOver(
    AppColors.surfaceContainerHigh.withValues(alpha: 0.8),
    AppColors.background,
  );

  final cases = <_ContrastCase>[
    const _ContrastCase(
      'onGradient on primary (button start)',
      AppColors.onGradient,
      AppColors.primary,
      4.5,
    ),
    _ContrastCase(
      'onGradient on primary gradient midpoint',
      AppColors.onGradient,
      Color.lerp(AppColors.primary, AppColors.primaryContainer, 0.5)!,
      4.5,
    ),
    const _ContrastCase(
      'onGradient on primaryContainer (button end / CTA)',
      AppColors.onGradient,
      AppColors.primaryContainer,
      4.5,
    ),
    const _ContrastCase(
      'onGradient on tertiary (cardio button start)',
      AppColors.onGradient,
      AppColors.tertiary,
      4.5,
    ),
    _ContrastCase(
      'onGradient on tertiary gradient midpoint',
      AppColors.onGradient,
      Color.lerp(AppColors.tertiary, AppColors.tertiaryContainer, 0.5)!,
      4.5,
    ),
    const _ContrastCase(
      'onGradient on tertiaryContainer (cardio button end)',
      AppColors.onGradient,
      AppColors.tertiaryContainer,
      4.5,
    ),
    const _ContrastCase(
      'onSurface on background (secondary button & body)',
      AppColors.onSurface,
      AppColors.background,
      4.5,
    ),
    const _ContrastCase(
      'onSurfaceVariant on background (secondary text, RPE numerals, drag hint)',
      AppColors.onSurfaceVariant,
      AppColors.background,
      4.5,
    ),
    const _ContrastCase(
      'onSurfaceVariant on surfaceContainerHigh (card secondary text)',
      AppColors.onSurfaceVariant,
      AppColors.surfaceContainerHigh,
      4.5,
    ),
    const _ContrastCase(
      'hint on surfaceContainerHighest (input hint)',
      AppColors.hint,
      AppColors.surfaceContainerHighest,
      4.5,
    ),
    const _ContrastCase(
      'hint on surfaceContainerHigh (picker search hint)',
      AppColors.hint,
      AppColors.surfaceContainerHigh,
      4.5,
    ),
    const _ContrastCase(
      'error on surfaceContainerHigh (ErrorBanner)',
      AppColors.error,
      AppColors.surfaceContainerHigh,
      4.5,
    ),
    const _ContrastCase(
      'error on errorContainer (zero-set Discard workout)',
      AppColors.error,
      AppColors.errorContainer,
      4.5,
    ),
    const _ContrastCase(
      'onPrimary on primary (Log set, Finish, selected chip)',
      AppColors.onPrimary,
      AppColors.primary,
      4.5,
    ),
    const _ContrastCase(
      'primary on background (links, FINISH)',
      AppColors.primary,
      AppColors.background,
      4.5,
    ),
    _ContrastCase(
      'onSurfaceVariant on nav bar (unselected bottom nav label)',
      AppColors.onSurfaceVariant,
      navSurface,
      4.5,
    ),
    _ContrastCase(
      'primary on nav bar (selected bottom nav label & icon)',
      AppColors.primary,
      navSurface,
      4.5,
    ),
    const _ContrastCase(
      'outline on background (input border, secondary button border)',
      AppColors.outline,
      AppColors.background,
      3.0,
    ),
    const _ContrastCase(
      'outline on surfaceContainerHigh (card input border)',
      AppColors.outline,
      AppColors.surfaceContainerHigh,
      3.0,
    ),
    const _ContrastCase(
      'outline on surfaceContainerLow (sheet input border)',
      AppColors.outline,
      AppColors.surfaceContainerLow,
      3.0,
    ),
    const _ContrastCase(
      'onGradient on secondary (nutrition button start)',
      AppColors.onGradient,
      AppColors.secondary,
      4.5,
    ),
    _ContrastCase(
      'onGradient on secondary gradient midpoint',
      AppColors.onGradient,
      Color.lerp(AppColors.secondary, AppColors.secondaryGradientEnd, 0.5)!,
      4.5,
    ),
    const _ContrastCase(
      'onGradient on secondaryGradientEnd (nutrition button end)',
      AppColors.onGradient,
      AppColors.secondaryGradientEnd,
      4.5,
    ),
    const _ContrastCase(
      'secondary on surfaceContainerLow (Nutrition app bar title)',
      AppColors.secondary,
      AppColors.surfaceContainerLow,
      4.5,
    ),
    const _ContrastCase(
      'secondary on surfaceContainerHigh (meal kcal & estimate total)',
      AppColors.secondary,
      AppColors.surfaceContainerHigh,
      4.5,
    ),
    const _ContrastCase(
      'secondary on secondaryContainer (Estimate badge & selected meal type chip)',
      AppColors.secondary,
      AppColors.secondaryContainer,
      4.5,
    ),
    const _ContrastCase(
      'secondary on background (meal form estimate buttons)',
      AppColors.secondary,
      AppColors.background,
      4.5,
    ),
    const _ContrastCase(
      'secondary on surfaceContainer (Daily targets kcal)',
      AppColors.secondary,
      AppColors.surfaceContainer,
      4.5,
    ),
    const _ContrastCase(
      'secondary on surfaceContainerHighest (Daily targets protein tile)',
      AppColors.secondary,
      AppColors.surfaceContainerHighest,
      4.5,
    ),
    const _ContrastCase(
      'primary on surfaceContainerHighest (Daily targets carbs tile)',
      AppColors.primary,
      AppColors.surfaceContainerHighest,
      4.5,
    ),
    const _ContrastCase(
      'tertiary on surfaceContainerHighest (Daily targets fat tile)',
      AppColors.tertiary,
      AppColors.surfaceContainerHighest,
      4.5,
    ),
    const _ContrastCase(
      'primary on surfaceContainer (Daily targets floor note)',
      AppColors.primary,
      AppColors.surfaceContainer,
      4.5,
    ),
    const _ContrastCase(
      'onSurfaceVariant on surfaceContainer (Daily targets disclaimer & labels)',
      AppColors.onSurfaceVariant,
      AppColors.surfaceContainer,
      4.5,
    ),
    const _ContrastCase(
      'onSecondary on secondary (photo notice & replace dialog confirm button)',
      AppColors.onSecondary,
      AppColors.secondary,
      4.5,
    ),
    const _ContrastCase(
      'tertiary on surfaceContainerLow (Cardio app bar title)',
      AppColors.tertiary,
      AppColors.surfaceContainerLow,
      4.5,
    ),
    const _ContrastCase(
      'tertiary on surfaceContainerHigh (7-day steps text & steps button)',
      AppColors.tertiary,
      AppColors.surfaceContainerHigh,
      4.5,
    ),
    const _ContrastCase(
      'tertiary on surfaceContainerHighest (Today row label & steps)',
      AppColors.tertiary,
      AppColors.surfaceContainerHighest,
      4.5,
    ),
    const _ContrastCase(
      'tertiary on background (Change day button)',
      AppColors.tertiary,
      AppColors.background,
      4.5,
    ),
    const _ContrastCase(
      'onSurface on surfaceContainerHighest (Today row minutes)',
      AppColors.onSurface,
      AppColors.surfaceContainerHighest,
      4.5,
    ),
    const _ContrastCase(
      'onSurfaceVariant on surfaceContainerHighest (Today row empty text)',
      AppColors.onSurfaceVariant,
      AppColors.surfaceContainerHighest,
      4.5,
    ),
    const _ContrastCase(
      'primary on surfaceContainerLow (AI Reviews app bar title)',
      AppColors.primary,
      AppColors.surfaceContainerLow,
      4.5,
    ),
    const _ContrastCase(
      'primary on surfaceContainerHigh (AI Reviews row icons & day labels)',
      AppColors.primary,
      AppColors.surfaceContainerHigh,
      4.5,
    ),
    const _ContrastCase(
      'onSurface on surfaceContainerHigh (AI Reviews card titles & notices)',
      AppColors.onSurface,
      AppColors.surfaceContainerHigh,
      4.5,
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
    testWidgets('WelcomeScreen logo icon meets >=3.0:1 on gradient', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            theme: AppTheme.darkTheme,
            home: const WelcomeScreen(),
          ),
        ),
      );

      final icon = tester.widget<Icon>(find.byIcon(Icons.route_outlined));
      expect(
        contrastRatio(icon.color!, AppColors.primary),
        greaterThanOrEqualTo(3.0),
      );
      expect(
        contrastRatio(icon.color!, AppColors.primaryContainer),
        greaterThanOrEqualTo(3.0),
      );
    });

    testWidgets(
      'WorkoutsRoutinesScreen empty Add New Routine button meets >=4.5:1',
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
              theme: AppTheme.darkTheme,
              home: const WorkoutsRoutinesScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final btn = tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Add New Routine'),
        );
        final bg = btn.style!.backgroundColor!.resolve({})!;
        final fg = btn.style!.foregroundColor!.resolve({})!;
        expect(contrastRatio(fg, bg), greaterThanOrEqualTo(4.5));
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
              theme: AppTheme.darkTheme,
              home: WorkoutFeedbackScreen(finishResult: makeResult(3)),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final rpe01 = tester.widget<Text>(find.text('01'));
        expect(
          contrastRatio(rpe01.style!.color!, AppColors.background),
          greaterThanOrEqualTo(4.5),
        );

        final dragHint = tester.widget<Text>(find.text('drag or tap'));
        final effectiveDragColor = _compositeOver(
          dragHint.style!.color!,
          AppColors.background,
        );
        expect(
          contrastRatio(effectiveDragColor, AppColors.background),
          greaterThanOrEqualTo(4.5),
        );

        final saveBtn = tester.widget<ElevatedButton>(
          find.widgetWithText(ElevatedButton, 'Save & Begin Recovery'),
        );
        final saveBg = saveBtn.style!.backgroundColor!.resolve({})!;
        final saveText = tester.widget<Text>(
          find.text('Save & Begin Recovery'),
        );
        expect(
          contrastRatio(saveText.style!.color!, saveBg),
          greaterThanOrEqualTo(4.5),
        );

        // Zero-sets Discard workout button
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              workoutRepositoryProvider.overrideWithValue(mockWorkoutRepo),
            ],
            child: MaterialApp(
              theme: AppTheme.darkTheme,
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
      'KineticBottomNav selected and unselected items are distinct and >=4.5:1 on nav bar surface',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.darkTheme,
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
        expect(selectedColor, equals(AppColors.primary));
        expect(selectedColor, isNot(equals(unselectedColor)));

        final selectedWeight = navBar.selectedLabelStyle?.fontWeight;
        final unselectedWeight = navBar.unselectedLabelStyle?.fontWeight;
        expect(selectedWeight, isNotNull);
        expect(unselectedWeight, isNotNull);
        expect(selectedWeight!.value, greaterThan(unselectedWeight!.value));

        final effectiveSelected = _compositeOver(selectedColor, navSurface);
        final effectiveUnselected = _compositeOver(unselectedColor, navSurface);
        expect(
          contrastRatio(effectiveSelected, navSurface),
          greaterThanOrEqualTo(4.5),
        );
        expect(
          contrastRatio(effectiveUnselected, navSurface),
          greaterThanOrEqualTo(4.5),
        );
      },
    );

    testWidgets(
      'KineticBottomNav orangeStyle meets >=4.5:1 text and >=3.0:1 pill icon contrast',
      (tester) async {
        await tester.pumpWidget(
          MaterialApp(
            theme: OrangeTheme.data,
            home: const Scaffold(
              bottomNavigationBar: KineticBottomNav(
                currentIndex: 4,
                orangeStyle: true,
              ),
            ),
          ),
        );

        final navBar = tester.widget<BottomNavigationBar>(
          find.byType(BottomNavigationBar),
        );
        expect(navBar.selectedItemColor, OrangeColors.text);
        expect(navBar.unselectedItemColor, OrangeColors.textSecondary);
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
