import 'dart:typed_data';

import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/models/muscle_group.dart';
import 'package:cutroute/core/theme/orange_theme.dart';
import 'package:cutroute/core/widgets/kinetic_button.dart';
import 'package:cutroute/features/auth/auth_repository.dart';
import 'package:cutroute/features/cardio/cardio_models.dart';
import 'package:cutroute/features/cardio/cardio_providers.dart';
import 'package:cutroute/features/cardio/cardio_repository.dart';
import 'package:cutroute/features/nutrition/meal_image_picker.dart';
import 'package:cutroute/features/nutrition/meal_photo_draft_store.dart';
import 'package:cutroute/features/nutrition/meal_repository.dart';
import 'package:cutroute/features/nutrition/nutrition_models.dart';
import 'package:cutroute/features/nutrition/nutrition_providers.dart';
import 'package:cutroute/features/nutrition/photo_consent_store.dart';
import 'package:cutroute/core/utils/consent_store.dart';
import 'package:cutroute/features/profile/profile_models.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/features/reviews/review_models.dart';
import 'package:cutroute/features/reviews/review_providers.dart';
import 'package:cutroute/features/reviews/review_repository.dart';
import 'package:cutroute/features/routines/routine_editor_controller.dart';
import 'package:cutroute/features/routines/routine_models.dart';
import 'package:cutroute/features/routines/routine_repository.dart';
import 'package:cutroute/features/workouts/workout_detail_providers.dart';
import 'package:cutroute/features/workouts/workout_models.dart';
import 'package:cutroute/features/workouts/workout_repository.dart';
import 'package:cutroute/main.dart';
import 'package:cutroute/screens/ai_reviews_hub_screen.dart';
import 'package:cutroute/screens/app_purpose_screen.dart';
import 'package:cutroute/screens/cardio_session_form_screen.dart';
import 'package:cutroute/screens/cardio_tracking_screen.dart';
import 'package:cutroute/screens/confirm_email_screen.dart';
import 'package:cutroute/screens/daily_targets_screen.dart';
import 'package:cutroute/screens/goal_details_screen.dart';
import 'package:cutroute/screens/meal_form_screen.dart';
import 'package:cutroute/screens/nutrition_tracking_screen.dart';
import 'package:cutroute/screens/onboarding_screen.dart';
import 'package:cutroute/screens/profile_screen.dart';
import 'package:cutroute/screens/review_detail_screen.dart';
import 'package:cutroute/screens/routine_editor_screen.dart';
import 'package:cutroute/screens/sign_in_screen.dart';
import 'package:cutroute/screens/sign_up_screen.dart';
import 'package:cutroute/screens/splash_screen.dart';
import 'package:cutroute/screens/steps_sheet.dart';
import 'package:cutroute/screens/welcome_screen.dart';
import 'package:cutroute/screens/workout_feedback_screen.dart';
import 'package:cutroute/screens/workouts_routines_screen.dart';
import 'package:cutroute/screens/your_details_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../test_utils/fake_profile_repository.dart';

class _MockRoutineRepo extends Mock implements RoutineRepository {}

class _MockWorkoutRepo extends Mock implements WorkoutRepository {}

class _MockMealRepo extends Mock implements MealRepository {}

class _MockCardioRepo extends Mock implements CardioRepository {}

class _MockReviewRepo extends Mock implements ReviewRepository {}

class _FixedMealPicker implements MealImagePicker {
  final PickedMealImage image;
  _FixedMealPicker(this.image);

  @override
  Future<PickedMealImage?> pick(MealImageSource source) async => image;

  @override
  Future<PickedMealImage?> retrieveLost() async => null;
}

class _SeededRoutineEditorController extends RoutineEditorController {
  final RoutineDraft _initial;
  _SeededRoutineEditorController(this._initial);

  @override
  RoutineDraft build() => RoutineEditorController.withCardIds(_initial);
}

class _SignedOutAuthRepo implements AuthRepository {
  final TokenStore _store = InMemoryTokenStore();

  @override
  TokenStore get tokenStore => _store;

  @override
  Future<RestoreResult> restore() async => RestoreResult.signedOut;

  @override
  Future<void> signIn(String email, String password) async {}

  @override
  Future<void> signOut() async {}

  @override
  Future<AuthResult> signUp(String email, String password) async =>
      const ConfirmationRequired(email: 'a@example.com');
}

class _FailingAuthRepo implements AuthRepository {
  final TokenStore _store = InMemoryTokenStore();
  final Object error;
  _FailingAuthRepo(this.error);

  @override
  TokenStore get tokenStore => _store;

  @override
  Future<RestoreResult> restore() async => RestoreResult.signedOut;

  @override
  Future<void> signIn(String email, String password) async => throw error;

  @override
  Future<void> signOut() async {}

  @override
  Future<AuthResult> signUp(String email, String password) async => throw error;
}

class _FailingPlanProfileRepo extends FakeProfileRepository {
  final Object planError;
  _FailingPlanProfileRepo(super.profile, this.planError);

  @override
  Future<Profile> calculatePlan() async => throw planError;
}

/// Every color from the deleted old AppColors palette except error,
/// errorContainer and onError, mapped by 24-bit RGB so translucent variants
/// are caught too.
const Map<int, String> _oldPaletteRgb = {
  0x131313: 'background/surface/onGradient',
  0x0E0E0E: 'surfaceContainerLowest',
  0x1C1B1B: 'surfaceContainerLow',
  0x201F1F: 'surfaceContainer',
  0x2A2A2A: 'surfaceContainerHigh',
  0x353534: 'surfaceContainerHighest',
  0x393939: 'surfaceBright',
  0xA7C8FF: 'primary',
  0x3291FF: 'primaryContainer',
  0xADD19A: 'secondary',
  0x7FAA69: 'secondaryGradientEnd',
  0x304E24: 'secondaryContainer',
  0xFFB4A9: 'tertiary',
  0xDE7062: 'tertiaryContainer',
  0xFFB74D: 'warning',
  0xE5E2E1: 'onBackground/onSurface',
  0xC0C6D5: 'onSurfaceVariant',
  0xADB5BD: 'hint',
  0x8A919F: 'outline',
  0x414753: 'outlineVariant',
  0x003061: 'onPrimary',
  0x1A3710: 'onSecondary',
  0x61120C: 'onTertiary',
};

const Set<int> _allowedErrorRgb = {
  0xFFB4AB, // OrangeColors.error
  0x93000A, // OrangeColors.errorContainer
  0x690005, // OrangeColors.onError
};

String? _matchOldColor(Color? color) {
  if (color == null || color.a == 0) return null;
  final rgb = color.toARGB32() & 0x00FFFFFF;
  if (_allowedErrorRgb.contains(rgb)) return null;
  return _oldPaletteRgb[rgb];
}

bool _isAllowedFontFamily(String family) {
  final normalized = family.toLowerCase().replaceAll(RegExp(r'[\s_-]'), '');
  return normalized.startsWith('inter') ||
      normalized.startsWith('bricolagegrotesque') ||
      normalized.startsWith('materialicons') ||
      normalized.startsWith('cupertinoicons');
}

String? _findDisallowedFont(TextStyle? style) {
  if (style == null) return null;
  final family = style.fontFamily;
  if (family != null && !_isAllowedFontFamily(family)) {
    return family;
  }
  final fallback = style.fontFamilyFallback;
  if (fallback != null) {
    for (final f in fallback) {
      if (!_isAllowedFontFamily(f)) return f;
    }
  }
  return null;
}

/// Walks every widget in the rendered tree (including open sheets/dialogs in
/// the Overlay) and returns human-readable violations for old [AppColors] or
/// disallowed fonts (anything other than Inter, Bricolage Grotesque, or icon fonts).
List<String> findOrangeLookViolations(WidgetTester tester) {
  final violations = <String>[];
  final seen = <String>{};

  void report(String where, String issue) {
    final msg = '$where: $issue';
    if (seen.add(msg)) violations.add(msg);
  }

  void checkColor(String where, String slot, Color? color) {
    final name = _matchOldColor(color);
    if (name != null) {
      report(
        where,
        '$slot uses AppColors.$name '
        '(0x${color!.toARGB32().toRadixString(16).toUpperCase()})',
      );
    }
  }

  void checkStyle(String where, String slot, TextStyle? style) {
    if (style == null) return;
    checkColor(where, '$slot.color', style.color);
    checkColor(where, '$slot.backgroundColor', style.backgroundColor);
    final badFont = _findDisallowedFont(style);
    if (badFont != null) {
      report(where, '$slot uses disallowed font ($badFont)');
    }
  }

  void checkSpan(String where, InlineSpan? span) {
    if (span == null) return;
    checkStyle(where, 'span', span.style);
    if (span is TextSpan && span.children != null) {
      for (final child in span.children!) {
        checkSpan(where, child);
      }
    }
  }

  void checkBorder(String where, String slot, BoxBorder? border) {
    if (border == null) return;
    checkColor(where, '$slot.top', border.top.color);
    checkColor(where, '$slot.bottom', border.bottom.color);
    if (border is Border) {
      checkColor(where, '$slot.left', border.left.color);
      checkColor(where, '$slot.right', border.right.color);
    }
  }

  void checkShape(String where, String slot, ShapeBorder? shape) {
    if (shape is OutlinedBorder && shape.side.style != BorderStyle.none) {
      checkColor(where, '$slot.side', shape.side.color);
    }
  }

  void checkDecoration(String where, String slot, Decoration? decoration) {
    if (decoration is BoxDecoration) {
      checkColor(where, '$slot.color', decoration.color);
      checkBorder(where, '$slot.border', decoration.border);
      final gradient = decoration.gradient;
      if (gradient != null) {
        for (var i = 0; i < gradient.colors.length; i++) {
          checkColor(where, '$slot.gradient[$i]', gradient.colors[i]);
        }
      }
      final shadows = decoration.boxShadow;
      if (shadows != null) {
        for (var i = 0; i < shadows.length; i++) {
          checkColor(where, '$slot.boxShadow[$i]', shadows[i].color);
        }
      }
    } else if (decoration is ShapeDecoration) {
      checkColor(where, '$slot.color', decoration.color);
      checkShape(where, '$slot.shape', decoration.shape);
      final gradient = decoration.gradient;
      if (gradient != null) {
        for (var i = 0; i < gradient.colors.length; i++) {
          checkColor(where, '$slot.gradient[$i]', gradient.colors[i]);
        }
      }
    }
  }

  void checkButtonStyle(String where, ButtonStyle? style) {
    if (style == null) return;
    const states = <WidgetState>{};
    checkColor(
      where,
      'backgroundColor',
      style.backgroundColor?.resolve(states),
    );
    checkColor(
      where,
      'foregroundColor',
      style.foregroundColor?.resolve(states),
    );
    final side = style.side?.resolve(states);
    if (side != null && side.style != BorderStyle.none) {
      checkColor(where, 'side', side.color);
    }
    checkShape(where, 'shape', style.shape?.resolve(states));
    checkStyle(where, 'textStyle', style.textStyle?.resolve(states));
  }

  void checkProgressValueColor(String where, Animation<Color?>? valueColor) {
    if (valueColor is AlwaysStoppedAnimation<Color?>) {
      checkColor(where, 'valueColor', valueColor.value);
    }
  }

  for (final element in tester.allElements) {
    final widget = element.widget;
    final where = widget.runtimeType.toString();

    if (widget is Text) {
      final label = widget.data != null ? '("${widget.data}")' : '';
      checkStyle('$where$label', 'style', widget.style);
      checkSpan('$where$label', widget.textSpan);
    } else if (widget is RichText) {
      final plain = widget.text.toPlainText();
      final short = plain.length > 32 ? '${plain.substring(0, 32)}...' : plain;
      checkSpan('$where("$short")', widget.text);
    } else if (widget is EditableText) {
      checkStyle(where, 'style', widget.style);
      checkColor(where, 'cursorColor', widget.cursorColor);
    } else if (widget is Icon) {
      checkColor(where, 'color', widget.color);
    } else if (widget is Container) {
      checkDecoration(where, 'decoration', widget.decoration);
      checkDecoration(
        where,
        'foregroundDecoration',
        widget.foregroundDecoration,
      );
    } else if (widget is DecoratedBox) {
      checkDecoration(where, 'decoration', widget.decoration);
    } else if (widget is Material) {
      checkColor(where, 'color', widget.color);
      checkShape(where, 'shape', widget.shape);
    } else if (widget is ColoredBox) {
      checkColor(where, 'color', widget.color);
    } else if (widget is Scaffold) {
      checkColor(where, 'backgroundColor', widget.backgroundColor);
    } else if (widget is AppBar) {
      checkColor(where, 'backgroundColor', widget.backgroundColor);
      checkColor(where, 'foregroundColor', widget.foregroundColor);
      checkColor(where, 'iconTheme.color', widget.iconTheme?.color);
      checkStyle(where, 'titleTextStyle', widget.titleTextStyle);
    } else if (widget is Card) {
      checkColor(where, 'color', widget.color);
      checkShape(where, 'shape', widget.shape);
    } else if (widget is LinearProgressIndicator) {
      checkColor(where, 'color', widget.color);
      checkColor(where, 'backgroundColor', widget.backgroundColor);
      checkProgressValueColor(where, widget.valueColor);
    } else if (widget is CircularProgressIndicator) {
      checkColor(where, 'color', widget.color);
      checkColor(where, 'backgroundColor', widget.backgroundColor);
      checkProgressValueColor(where, widget.valueColor);
    } else if (widget is Divider) {
      checkColor(where, 'color', widget.color);
    } else if (widget is CircleAvatar) {
      checkColor(where, 'backgroundColor', widget.backgroundColor);
      checkColor(where, 'foregroundColor', widget.foregroundColor);
    } else if (widget is BottomNavigationBar) {
      checkColor(where, 'backgroundColor', widget.backgroundColor);
      checkColor(where, 'selectedItemColor', widget.selectedItemColor);
      checkColor(where, 'unselectedItemColor', widget.unselectedItemColor);
      checkStyle(where, 'selectedLabelStyle', widget.selectedLabelStyle);
      checkStyle(where, 'unselectedLabelStyle', widget.unselectedLabelStyle);
    } else if (widget is AlertDialog) {
      checkColor(where, 'backgroundColor', widget.backgroundColor);
      checkStyle(where, 'titleTextStyle', widget.titleTextStyle);
      checkStyle(where, 'contentTextStyle', widget.contentTextStyle);
    } else if (widget is ButtonStyleButton) {
      checkButtonStyle(where, widget.style);
    } else if (widget is RefreshIndicator) {
      checkColor(where, 'color', widget.color);
      checkColor(where, 'backgroundColor', widget.backgroundColor);
    } else if (widget is InputDecorator) {
      final d = widget.decoration;
      checkColor(where, 'fillColor', d.fillColor);
      checkStyle(where, 'hintStyle', d.hintStyle);
      checkStyle(where, 'labelStyle', d.labelStyle);
      checkStyle(where, 'floatingLabelStyle', d.floatingLabelStyle);
      checkStyle(where, 'helperStyle', d.helperStyle);
      checkStyle(where, 'errorStyle', d.errorStyle);
      checkShape(where, 'border', d.border);
      checkShape(where, 'enabledBorder', d.enabledBorder);
      checkShape(where, 'focusedBorder', d.focusedBorder);
    } else if (widget is PopupMenuButton) {
      checkColor(where, 'color', widget.color);
    }
  }

  return violations;
}

/// Returns human-readable labels for all filled orange buttons visible in the
/// active (current) modal route: any primary [KineticButton] or any
/// [FilledButton] whose rendered fill matches [OrangeColors.accent].
List<String> findFilledOrangeButtons(WidgetTester tester) {
  final accentRgb = OrangeColors.accent.toARGB32() & 0x00FFFFFF;
  final found = <String>[];

  String labelFor(Element element) {
    final texts = <String>[];
    void visit(Element e) {
      final w = e.widget;
      if (w is Text && w.data != null && w.data!.trim().isNotEmpty) {
        texts.add(w.data!.trim());
      }
      e.visitChildren(visit);
    }

    visit(element);
    return texts.isEmpty ? '<no label>' : texts.join(' ');
  }

  for (final element in tester.allElements) {
    final route = ModalRoute.of(element);
    if (route != null && !route.isCurrent) continue;

    final widget = element.widget;
    if (widget is KineticButton &&
        widget.variant == KineticButtonVariant.primary) {
      found.add('KineticButton("${widget.text}")');
    } else if (widget is FilledButton) {
      final states = widget.onPressed == null
          ? const <WidgetState>{WidgetState.disabled}
          : const <WidgetState>{};
      final theme = Theme.of(element);
      final bg =
          widget.style?.backgroundColor?.resolve(states) ??
          theme.filledButtonTheme.style?.backgroundColor?.resolve(states) ??
          (widget.onPressed == null ? null : theme.colorScheme.primary);
      Color? renderedBg;
      void findMaterial(Element e) {
        if (renderedBg != null) return;
        final w = e.widget;
        if (w is Material && w.color != null) {
          renderedBg = w.color;
          return;
        }
        e.visitChildren(findMaterial);
      }

      findMaterial(element);
      final effective = renderedBg ?? bg;
      if (effective != null &&
          effective.a > 0 &&
          (effective.toARGB32() & 0x00FFFFFF) == accentRgb) {
        found.add('FilledButton("${labelFor(element)}")');
      }
    }
  }

  return found;
}

/// Returns human-readable violations for any error color ([OrangeColors.error]
/// or [OrangeColors.errorContainer]) anywhere in the widget tree.
List<String> findErrorColorUsages(WidgetTester tester) {
  final errorRgb = OrangeColors.error.toARGB32() & 0x00FFFFFF;
  final errorContainerRgb = OrangeColors.errorContainer.toARGB32() & 0x00FFFFFF;
  final found = <String>[];

  void checkColor(String where, Color? color) {
    if (color == null || color.a == 0) return;
    final rgb = color.toARGB32() & 0x00FFFFFF;
    if (rgb == errorRgb || rgb == errorContainerRgb) {
      found.add(
        '$where: 0x${color.toARGB32().toRadixString(16).toUpperCase()}',
      );
    }
  }

  void checkStyle(String where, TextStyle? style) {
    if (style == null) return;
    checkColor('$where.color', style.color);
    checkColor('$where.backgroundColor', style.backgroundColor);
  }

  void checkSpan(String where, InlineSpan? span) {
    if (span == null) return;
    checkStyle(where, span.style);
    if (span is TextSpan && span.children != null) {
      for (final child in span.children!) {
        checkSpan(where, child);
      }
    }
  }

  void checkBorder(String where, BoxBorder? border) {
    if (border == null) return;
    checkColor('$where.top', border.top.color);
    checkColor('$where.bottom', border.bottom.color);
    if (border is Border) {
      checkColor('$where.left', border.left.color);
      checkColor('$where.right', border.right.color);
    }
  }

  void checkShape(String where, ShapeBorder? shape) {
    if (shape is OutlinedBorder && shape.side.style != BorderStyle.none) {
      checkColor('$where.side', shape.side.color);
    }
  }

  for (final element in tester.allElements) {
    final w = element.widget;
    final where = w.runtimeType.toString();

    if (w is Text) {
      final label = w.data != null ? '("${w.data}")' : '';
      checkStyle('$where$label', w.style);
      checkSpan('$where$label', w.textSpan);
    } else if (w is RichText) {
      final plain = w.text.toPlainText();
      final short = plain.length > 32 ? '${plain.substring(0, 32)}...' : plain;
      checkSpan('$where("$short")', w.text);
    } else if (w is Icon) {
      checkColor(where, w.color);
    } else if (w is Container && w.decoration is BoxDecoration) {
      final d = w.decoration! as BoxDecoration;
      checkColor(where, d.color);
      checkBorder(where, d.border);
    } else if (w is DecoratedBox && w.decoration is BoxDecoration) {
      final d = w.decoration as BoxDecoration;
      checkColor(where, d.color);
      checkBorder(where, d.border);
    } else if (w is Material) {
      checkColor(where, w.color);
      checkShape(where, w.shape);
    } else if (w is ColoredBox) {
      checkColor(where, w.color);
    } else if (w is Divider) {
      checkColor(where, w.color);
    } else if (w is CircleAvatar) {
      checkColor(where, w.backgroundColor);
      checkColor(where, w.foregroundColor);
    } else if (w is LinearProgressIndicator) {
      checkColor(where, w.color);
      checkColor(where, w.backgroundColor);
      if (w.valueColor is AlwaysStoppedAnimation<Color?>) {
        checkColor(
          where,
          (w.valueColor! as AlwaysStoppedAnimation<Color?>).value,
        );
      }
    } else if (w is CircularProgressIndicator) {
      checkColor(where, w.color);
      checkColor(where, w.backgroundColor);
      if (w.valueColor is AlwaysStoppedAnimation<Color?>) {
        checkColor(
          where,
          (w.valueColor! as AlwaysStoppedAnimation<Color?>).value,
        );
      }
    } else if (w is ButtonStyleButton) {
      const states = <WidgetState>{};
      checkColor(
        '$where.backgroundColor',
        w.style?.backgroundColor?.resolve(states),
      );
      checkColor(
        '$where.foregroundColor',
        w.style?.foregroundColor?.resolve(states),
      );
      final side = w.style?.side?.resolve(states);
      if (side != null && side.style != BorderStyle.none) {
        checkColor('$where.side', side.color);
      }
    }
  }

  return found;
}

class _OrangeLookCase {
  final String name;
  final Widget screen;
  final List<Override> overrides;
  final Future<void> Function(WidgetTester tester)? interact;

  const _OrangeLookCase({
    required this.name,
    required this.screen,
    this.overrides = const [],
    this.interact,
  });
}

void main() {
  final fixedNow = DateTime(2026, 12, 14, 12, 30);

  const sampleRoutine = Routine(
    id: 'r-1',
    name: 'Upper Body',
    notes: 'Focus on clean reps.',
    exercises: [
      RoutineExercise(
        id: 're-1',
        exerciseId: 'ex-1',
        name: 'Bench Press',
        muscleGroup: MuscleGroup.chest,
        sortOrder: 0,
        targetSets: 3,
      ),
    ],
  );

  final activeSession = WorkoutSession(
    id: 's-active',
    routineId: 'r-1',
    startTime: DateTime.utc(2026, 12, 14, 11),
    status: 'in_progress',
    localDate: '2026-12-14',
    sets: const [
      LoggedSet(
        clientId: 'c-1',
        exerciseId: 'ex-1',
        setNumber: 1,
        weightKg: 60,
        reps: 8,
      ),
    ],
  );

  final sampleMeal = Meal(
    id: 'm-1',
    userId: 'u-1',
    name: 'Chicken Bowl',
    calories: 620,
    proteinG: 48,
    carbsG: 56,
    fatG: 16,
    fiberG: 8,
    mealType: MealType.lunch,
    date: '2026-12-14',
    source: MealSource.photo,
    createdAt: DateTime.utc(2026, 12, 14, 12),
    updatedAt: DateTime.utc(2026, 12, 14, 12),
  );

  final sampleSummary = DailySummary(
    date: '2026-12-14',
    targets: const MealTargets(
      dailyCalorieTarget: 2000,
      dailyProteinTargetG: 150,
      dailyCarbsTargetG: 200,
      dailyFatTargetG: 65,
    ),
    consumed: const MealConsumed(
      calories: 1200,
      proteinG: 90,
      carbsG: 120,
      fatG: 40,
      fiberG: 18,
    ),
  );

  final sampleEmptySummary = DailySummary(
    date: '2026-12-14',
    targets: null,
    consumed: const MealConsumed(
      calories: 0,
      proteinG: 0,
      carbsG: 0,
      fatG: 0,
      fiberG: 0,
    ),
  );

  final sampleSteps = [
    StepDay(
      id: 'st-1',
      userId: 'u-1',
      stepCount: 9240,
      date: '2026-12-14',
      createdAt: DateTime.utc(2026, 12, 14),
      updatedAt: DateTime.utc(2026, 12, 14),
    ),
  ];

  final sampleCardio = [
    CardioSession(
      id: 'c-1',
      userId: 'u-1',
      activityType: CardioType.running,
      intensity: CardioIntensity.moderate,
      durationMinutes: 35,
      caloriesBurned: 320,
      distanceKm: 5.5,
      date: '2026-12-14',
      createdAt: DateTime.utc(2026, 12, 14, 8),
      updatedAt: DateTime.utc(2026, 12, 14, 8),
    ),
  ];

  List<Override> workoutsOverrides({
    required List<Routine> routines,
    WorkoutSession? active,
    List<DateTime> calendar = const [],
  }) {
    final routineRepo = _MockRoutineRepo();
    final workoutRepo = _MockWorkoutRepo();
    when(() => routineRepo.list()).thenAnswer((_) async => routines);
    when(() => workoutRepo.active()).thenAnswer((_) async => active);
    when(() => workoutRepo.calendar(any())).thenAnswer((_) async => calendar);
    return [
      routineRepositoryProvider.overrideWithValue(routineRepo),
      workoutRepositoryProvider.overrideWithValue(workoutRepo),
      profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
      workoutsClockProvider.overrideWithValue(() => fixedNow),
    ];
  }

  List<Override> nutritionOverrides({
    required List<Meal> meals,
    required DailySummary summary,
  }) {
    final mealRepo = _MockMealRepo();
    when(() => mealRepo.listForDate(any())).thenAnswer((_) async => meals);
    when(() => mealRepo.summaryForDate(any())).thenAnswer((_) async => summary);
    return [
      mealRepositoryProvider.overrideWithValue(mealRepo),
      nutritionClockProvider.overrideWithValue(() => fixedNow),
    ];
  }

  List<Override> cardioOverrides({
    required List<StepDay> steps,
    required List<CardioSession> sessions,
  }) {
    final cardioRepo = _MockCardioRepo();
    when(
      () => cardioRepo.listSteps(days: any(named: 'days')),
    ).thenAnswer((_) async => steps);
    when(
      () => cardioRepo.listSessions(days: any(named: 'days')),
    ).thenAnswer((_) async => sessions);
    return [
      cardioRepositoryProvider.overrideWithValue(cardioRepo),
      profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
      cardioClockProvider.overrideWithValue(() => fixedNow),
    ];
  }

  const fullProfile = Profile(
    email: 'alex@example.com',
    gender: Gender.male,
    age: 30,
    heightCm: 180,
    weightKg: 80,
    activityLevel: ProfileActivityLevel.moderatelyActive,
    goal: ProfileGoal.loseFat,
    targetWeightKg: 74,
    maintenanceCalories: 2310,
    dailyCalorieTarget: 1800,
    dailyProteinTargetG: 160,
    dailyCarbsTargetG: 180,
    dailyFatTargetG: 50,
    stepGoal: 10000,
    floorApplied: true,
    onboardingCompleted: true,
  );

  final sampleReview = Review(
    id: 'rev-1',
    reviewType: ReviewType.dailyWorkout,
    date: '2026-12-14',
    reviewText:
        'Solid upper body session with clean sets.\n\n'
        'What went well\n'
        '• Kept reps steady on bench press.\n\n'
        'Try next\n'
        '• Add 2.5 kg next time.',
    createdAt: DateTime.utc(2026, 12, 14, 10),
    updatedAt: DateTime.utc(2026, 12, 14, 10),
  );

  List<Override> reviewOverrides({
    required List<Review> reviews,
    bool consentAccepted = true,
  }) {
    final reviewRepo = _MockReviewRepo();
    when(
      () => reviewRepo.quota(),
    ).thenAnswer((_) async => const ReviewQuota(dailyLimit: 10, remaining: 7));
    when(() => reviewRepo.list(days: 30)).thenAnswer((_) async => reviews);
    return [
      reviewRepositoryProvider.overrideWithValue(reviewRepo),
      reviewsClockProvider.overrideWithValue(() => fixedNow),
      reviewConsentStoreProvider.overrideWithValue(
        InMemoryConsentStore(accepted: consentAccepted),
      ),
    ];
  }

  const sampleEstimate = MealEstimate(
    dishes: [
      EstimatedDish(
        name: 'Chicken breast',
        calories: 320,
        proteinG: 45,
        carbsG: 0,
        fatG: 14,
      ),
    ],
    total: EstimatedTotals(calories: 320, proteinG: 45, carbsG: 0, fatG: 14),
    confidence: EstimateConfidence.medium,
    source: MealSource.photo,
  );

  List<Override> mealFormOverrides({
    bool consentAccepted = true,
    List<Meal> recents = const [],
  }) {
    final mealRepo = _MockMealRepo();
    when(
      () => mealRepo.recent(limit: any(named: 'limit')),
    ).thenAnswer((_) async => recents);
    when(
      () => mealRepo.estimate(
        text: any(named: 'text'),
        imageBytes: any(named: 'imageBytes'),
        mimeType: any(named: 'mimeType'),
        cancelToken: any(named: 'cancelToken'),
      ),
    ).thenAnswer((_) async => sampleEstimate);
    final picker = _FixedMealPicker(
      PickedMealImage(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 0x01, 0x02])),
    );
    return [
      mealRepositoryProvider.overrideWithValue(mealRepo),
      nutritionClockProvider.overrideWithValue(() => fixedNow),
      mealImagePickerProvider.overrideWithValue(picker),
      photoConsentStoreProvider.overrideWithValue(
        InMemoryPhotoConsentStore(accepted: consentAccepted),
      ),
      mealPhotoDraftStoreProvider.overrideWithValue(
        InMemoryMealPhotoDraftStore(),
      ),
    ];
  }

  List<Override> routineEditorOverrides({
    List<Routine> routines = const [],
    List<Exercise> exercises = const [],
  }) {
    final routineRepo = _MockRoutineRepo();
    when(() => routineRepo.list()).thenAnswer((_) async => routines);
    when(
      () => routineRepo.searchExercises(any()),
    ).thenAnswer((_) async => exercises);
    return [
      routineRepositoryProvider.overrideWithValue(routineRepo),
      routineEditorControllerProvider.overrideWith(
        () => _SeededRoutineEditorController(
          routines.isEmpty
              ? const RoutineDraft(name: '')
              : const RoutineDraft(
                  name: 'Upper Body',
                  notes: 'Warm up first.',
                  exercises: [
                    RoutineExerciseDraft(
                      exerciseId: 'ex-1',
                      name: 'Bench Press',
                      muscleGroup: MuscleGroup.chest,
                      sortOrder: 0,
                      targetSets: 3,
                      targetRepsMin: 8,
                      targetRepsMax: 12,
                      startWeightKg: 60,
                    ),
                  ],
                ),
        ),
      ),
    ];
  }

  final sampleFinishResult = FinishResult(
    session: WorkoutSession(
      id: 'sess-fb',
      startTime: DateTime.utc(2026, 12, 14, 11, 45),
      status: 'completed',
      localDate: '2026-12-14',
    ),
    setsLogged: 6,
    durationMinutes: 40,
    muscleGroups: const [
      MuscleGroup.chest,
      MuscleGroup.shoulders,
      MuscleGroup.triceps,
    ],
  );

  final zeroSetsFinishResult = FinishResult(
    session: WorkoutSession(
      id: 'sess-empty',
      startTime: DateTime.utc(2026, 12, 14, 12),
      status: 'completed',
      localDate: '2026-12-14',
    ),
    setsLogged: 0,
    durationMinutes: 5,
    muscleGroups: const [],
  );

  testWidgets('CutRouteApp provides OrangeTheme.data to screens', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authRepositoryProvider.overrideWithValue(_SignedOutAuthRepo()),
        ],
        child: const CutRouteApp(),
      ),
    );
    await tester.pumpAndSettle();

    final screenContext = tester.element(find.byType(WelcomeScreen));
    final theme = Theme.of(screenContext);
    expect(theme.colorScheme.primary, OrangeColors.accent);
    expect(theme.scaffoldBackgroundColor, OrangeColors.background);
  });

  // Later restyle batches can add screens in one line each.
  final cases = <_OrangeLookCase>[
    _OrangeLookCase(
      name: 'Workouts with data and resume card',
      screen: const WorkoutsRoutinesScreen(),
      overrides: workoutsOverrides(
        routines: const [sampleRoutine],
        active: activeSession,
        calendar: [DateTime(2026, 12, 10), DateTime(2026, 12, 14)],
      ),
    ),
    _OrangeLookCase(
      name: 'Workouts empty',
      screen: const WorkoutsRoutinesScreen(),
      overrides: workoutsOverrides(routines: const []),
    ),
    _OrangeLookCase(
      name: 'Workouts routine preview sheet',
      screen: const WorkoutsRoutinesScreen(),
      overrides: workoutsOverrides(routines: const [sampleRoutine]),
      interact: (tester) async {
        await tester.ensureVisible(find.text('Upper Body'));
        await tester.tap(find.text('Upper Body'));
        await tester.pumpAndSettle();
        expect(find.text('Start workout'), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'Workouts discard dialog',
      screen: const WorkoutsRoutinesScreen(),
      overrides: workoutsOverrides(
        routines: const [sampleRoutine],
        active: activeSession,
      ),
      interact: (tester) async {
        await tester.ensureVisible(find.text('Discard'));
        await tester.tap(find.text('Discard'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'Nutrition with data',
      screen: const NutritionTrackingScreen(),
      overrides: nutritionOverrides(
        meals: [sampleMeal],
        summary: sampleSummary,
      ),
    ),
    _OrangeLookCase(
      name: 'Nutrition empty',
      screen: const NutritionTrackingScreen(),
      overrides: nutritionOverrides(
        meals: const [],
        summary: sampleEmptySummary,
      ),
    ),
    _OrangeLookCase(
      name: 'Nutrition meal delete dialog',
      screen: const NutritionTrackingScreen(),
      overrides: nutritionOverrides(
        meals: [sampleMeal],
        summary: sampleSummary,
      ),
      interact: (tester) async {
        final menuBtn = find.byTooltip('Meal actions for Chicken Bowl');
        await tester.ensureVisible(menuBtn);
        await tester.tap(menuBtn);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'Cardio with data',
      screen: const CardioTrackingScreen(),
      overrides: cardioOverrides(steps: sampleSteps, sessions: sampleCardio),
    ),
    _OrangeLookCase(
      name: 'Cardio empty',
      screen: const CardioTrackingScreen(),
      overrides: cardioOverrides(steps: const [], sessions: const []),
    ),
    _OrangeLookCase(
      name: 'Cardio steps sheet',
      screen: const CardioTrackingScreen(),
      overrides: cardioOverrides(steps: sampleSteps, sessions: sampleCardio),
      interact: (tester) async {
        await tester.ensureVisible(find.text('Change'));
        await tester.tap(find.text('Change'));
        await tester.pumpAndSettle();
        expect(find.byType(StepsSheet), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'Cardio delete dialog',
      screen: const CardioTrackingScreen(),
      overrides: cardioOverrides(steps: sampleSteps, sessions: sampleCardio),
      interact: (tester) async {
        final deleteBtn = find.byTooltip('Delete Running session');
        await tester.ensureVisible(deleteBtn);
        await tester.tap(deleteBtn);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'Profile with targets',
      screen: const ProfileScreen(),
      overrides: [
        profileRepositoryProvider.overrideWithValue(
          FakeProfileRepository(fullProfile),
        ),
      ],
    ),
    _OrangeLookCase(
      name: 'Profile step goal dialog',
      screen: const ProfileScreen(),
      overrides: [
        profileRepositoryProvider.overrideWithValue(
          FakeProfileRepository(fullProfile),
        ),
      ],
      interact: (tester) async {
        final editBtn = find.byTooltip('Edit step goal');
        await tester.ensureVisible(editBtn);
        await tester.tap(editBtn);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'Your details',
      screen: const YourDetailsScreen(),
      overrides: [
        profileRepositoryProvider.overrideWithValue(
          FakeProfileRepository(fullProfile),
        ),
      ],
    ),
    _OrangeLookCase(
      name: 'AI reviews hub with data',
      screen: const AiReviewsHubScreen(),
      overrides: reviewOverrides(reviews: [sampleReview]),
    ),
    _OrangeLookCase(
      name: 'AI reviews hub empty',
      screen: const AiReviewsHubScreen(),
      overrides: reviewOverrides(reviews: const []),
    ),
    _OrangeLookCase(
      name: 'AI reviews Google consent dialog',
      screen: const AiReviewsHubScreen(),
      overrides: reviewOverrides(reviews: const [], consentAccepted: false),
      interact: (tester) async {
        await tester.tap(find.text("Review today's workout"));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'Review detail',
      screen: ReviewDetailScreen(review: sampleReview),
      overrides: reviewOverrides(reviews: [sampleReview]),
    ),
    _OrangeLookCase(
      name: 'Review detail redo dialog',
      screen: ReviewDetailScreen(review: sampleReview),
      overrides: reviewOverrides(reviews: [sampleReview]),
      interact: (tester) async {
        await tester.ensureVisible(find.text('Redo'));
        await tester.tap(find.text('Redo'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'Meal form with recents, estimate, and hint',
      screen: MealFormScreen(
        args: MealFormArgs(mode: MealFormMode.add, date: fixedNow),
      ),
      overrides: mealFormOverrides(recents: [sampleMeal]),
      interact: (tester) async {
        await tester.ensureVisible(find.text('Take a photo'));
        await tester.tap(find.text('Take a photo'));
        await tester.pumpAndSettle();
        final estimateButton = find.widgetWithText(OutlinedButton, 'Estimate');
        await tester.ensureVisible(estimateButton);
        await tester.pumpAndSettle();
        await tester.tap(estimateButton);
        await tester.pumpAndSettle();
        // Enter calories that mismatch macros to display the advisory hint.
        await tester.ensureVisible(find.byType(TextField).at(1));
        await tester.enterText(find.byType(TextField).at(1), '900');
        await tester.pump(const Duration(milliseconds: 800));
        await tester.pumpAndSettle();
        // The preview's button and the summary card's title.
        expect(find.text('Estimate'), findsNWidgets(2));
      },
    ),
    _OrangeLookCase(
      name: 'Meal form AI photo consent dialog',
      screen: MealFormScreen(
        args: MealFormArgs(mode: MealFormMode.add, date: fixedNow),
      ),
      overrides: mealFormOverrides(consentAccepted: false),
      interact: (tester) async {
        await tester.ensureVisible(find.text('Take a photo'));
        await tester.tap(find.text('Take a photo'));
        await tester.pumpAndSettle();
        expect(find.text('Photos are sent to Google'), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'Meal form replace numbers dialog',
      screen: MealFormScreen(
        args: MealFormArgs(mode: MealFormMode.add, date: fixedNow),
      ),
      overrides: mealFormOverrides(consentAccepted: true),
      interact: (tester) async {
        await tester.ensureVisible(find.byType(TextField).at(1));
        await tester.enterText(find.byType(TextField).at(1), '500');
        await tester.ensureVisible(find.text('Take a photo'));
        await tester.tap(find.text('Take a photo'));
        await tester.pumpAndSettle();
        final estimateButton = find.widgetWithText(OutlinedButton, 'Estimate');
        await tester.ensureVisible(estimateButton);
        await tester.pumpAndSettle();
        await tester.tap(estimateButton);
        await tester.pumpAndSettle();
        expect(
          find.text('Replace your numbers with the estimate?'),
          findsOneWidget,
        );
      },
    ),
    _OrangeLookCase(
      name: 'Meal form discard dialog',
      screen: MealFormScreen(
        args: MealFormArgs(mode: MealFormMode.add, date: fixedNow),
      ),
      overrides: mealFormOverrides(),
      interact: (tester) async {
        await tester.enterText(find.byType(TextField).at(0), 'Oats');
        await tester.pump();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Discard changes?'), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'Routine editor empty',
      screen: const RoutineEditorScreen(),
      overrides: routineEditorOverrides(),
    ),
    _OrangeLookCase(
      name: 'Routine editor with exercises',
      screen: const RoutineEditorScreen(routineId: 'r-1'),
      overrides: routineEditorOverrides(
        routines: const [sampleRoutine],
        exercises: const [
          Exercise(
            id: 'ex-1',
            name: 'Bench Press',
            muscleGroup: MuscleGroup.chest,
          ),
        ],
      ),
    ),
    _OrangeLookCase(
      name: 'Routine editor exercise picker sheet',
      screen: const RoutineEditorScreen(),
      overrides: routineEditorOverrides(
        exercises: const [
          Exercise(
            id: 'ex-1',
            name: 'Bench Press',
            muscleGroup: MuscleGroup.chest,
          ),
        ],
      ),
      interact: (tester) async {
        await tester.tap(find.textContaining(RegExp(r'Add [Ee]xercise')).first);
        await tester.pumpAndSettle();
        expect(find.text('Bench Press'), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'Routine editor exercise picker custom create',
      screen: const RoutineEditorScreen(),
      overrides: routineEditorOverrides(exercises: const []),
      interact: (tester) async {
        await tester.tap(find.textContaining(RegExp(r'Add [Ee]xercise')).first);
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).last, 'Cable Fly');
        await tester.pumpAndSettle();
        await tester.tap(find.text("Create 'Cable Fly'"));
        await tester.pumpAndSettle();
        expect(find.text('Chest'), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'Routine editor discard dialog',
      screen: const RoutineEditorScreen(),
      overrides: routineEditorOverrides(),
      interact: (tester) async {
        await tester.enterText(find.byType(TextFormField).first, 'Push');
        await tester.pump();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Discard changes?'), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'Cardio session form',
      screen: const CardioSessionFormScreen(),
      overrides: cardioOverrides(steps: const [], sessions: const []),
    ),
    _OrangeLookCase(
      name: 'Cardio session form discard dialog',
      screen: const CardioSessionFormScreen(),
      overrides: cardioOverrides(steps: const [], sessions: const []),
      interact: (tester) async {
        await tester.tap(find.text('Running'));
        await tester.pump();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Discard changes?'), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'Workout feedback screen',
      screen: WorkoutFeedbackScreen(finishResult: sampleFinishResult),
      overrides: [
        workoutRepositoryProvider.overrideWithValue(_MockWorkoutRepo()),
      ],
    ),
    _OrangeLookCase(
      name: 'Workout feedback zero sets',
      screen: WorkoutFeedbackScreen(finishResult: zeroSetsFinishResult),
      overrides: [
        workoutRepositoryProvider.overrideWithValue(_MockWorkoutRepo()),
      ],
    ),
    _OrangeLookCase(
      name: 'Workout feedback discard dialog',
      screen: WorkoutFeedbackScreen(finishResult: zeroSetsFinishResult),
      overrides: [
        workoutRepositoryProvider.overrideWithValue(_MockWorkoutRepo()),
      ],
      interact: (tester) async {
        await tester.tap(find.text('Discard workout'));
        await tester.pumpAndSettle();
        expect(find.text('Discard this workout?'), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'Splash screen',
      screen: const SplashScreen(),
      // Indeterminate spinner never settles; pump once without settling.
    ),
    const _OrangeLookCase(name: 'Welcome screen', screen: WelcomeScreen()),
    _OrangeLookCase(
      name: 'Sign in screen',
      screen: const SignInScreen(),
      overrides: [
        authRepositoryProvider.overrideWithValue(_SignedOutAuthRepo()),
      ],
    ),
    _OrangeLookCase(
      name: 'Sign in wrong password error',
      screen: const SignInScreen(),
      overrides: [
        authRepositoryProvider.overrideWithValue(
          _FailingAuthRepo(const ApiException.unauthorized('Unauthorized')),
        ),
      ],
      interact: (tester) async {
        await tester.enterText(find.byType(TextField).at(0), 'a@example.com');
        await tester.enterText(find.byType(TextField).at(1), 'wrongpass');
        await tester.tap(find.byType(KineticButton));
        await tester.pumpAndSettle();
        expect(find.text('Email or password is wrong.'), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'Sign up screen',
      screen: const SignUpScreen(),
      overrides: [
        authRepositoryProvider.overrideWithValue(_SignedOutAuthRepo()),
      ],
    ),
    _OrangeLookCase(
      name: 'Sign up failed error',
      screen: const SignUpScreen(),
      overrides: [
        authRepositoryProvider.overrideWithValue(
          _FailingAuthRepo(const ApiException.server()),
        ),
      ],
      interact: (tester) async {
        await tester.enterText(find.byType(TextField).at(0), 'a@example.com');
        await tester.enterText(find.byType(TextField).at(1), 'password123');
        await tester.enterText(find.byType(TextField).at(2), 'password123');
        await tester.ensureVisible(find.byType(KineticButton));
        await tester.tap(find.byType(KineticButton));
        await tester.pumpAndSettle();
        expect(
          find.text(
            'Something went wrong on our side. Please try again in a moment.',
          ),
          findsOneWidget,
        );
      },
    ),
    const _OrangeLookCase(
      name: 'Confirm email screen',
      screen: ConfirmEmailScreen(email: 'alex@example.com'),
    ),
    _OrangeLookCase(
      name: 'Onboarding step 1',
      screen: const OnboardingScreen(),
      overrides: [
        profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
      ],
    ),
    _OrangeLookCase(
      name: 'Onboarding step 1 failed save',
      screen: const OnboardingScreen(),
      overrides: [
        profileRepositoryProvider.overrideWithValue(
          FakeProfileRepository()..updateError = const ApiException.offline(),
        ),
      ],
      interact: (tester) async {
        await tester.enterText(find.byType(TextField).at(0), '30');
        await tester.ensureVisible(find.byType(KineticButton));
        await tester.tap(find.byType(KineticButton));
        await tester.pumpAndSettle();
        expect(find.text('Try again'), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'App purpose step 2',
      screen: const AppPurposeScreen(),
      overrides: [
        profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
      ],
    ),
    _OrangeLookCase(
      name: 'App purpose step 2 failed save',
      screen: const AppPurposeScreen(),
      overrides: [
        profileRepositoryProvider.overrideWithValue(
          FakeProfileRepository()..updateError = const ApiException.server(),
        ),
      ],
      interact: (tester) async {
        await tester.tap(find.text('Tracking only'));
        await tester.pumpAndSettle();
        expect(find.text('Try again'), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'Goal details step 3',
      screen: const GoalDetailsScreen(),
      overrides: [
        profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
      ],
    ),
    _OrangeLookCase(
      name: 'Goal details step 3 failed save',
      screen: const GoalDetailsScreen(),
      overrides: [
        profileRepositoryProvider.overrideWithValue(
          FakeProfileRepository()..updateError = const ApiException.server(),
        ),
      ],
      interact: (tester) async {
        await tester.ensureVisible(find.byType(KineticButton));
        await tester.tap(find.byType(KineticButton));
        await tester.pumpAndSettle();
        expect(find.text('Try again'), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'Daily targets with targets',
      screen: const DailyTargetsScreen(initialProfile: fullProfile),
      overrides: [
        profileRepositoryProvider.overrideWithValue(
          FakeProfileRepository(fullProfile),
        ),
      ],
    ),
    _OrangeLookCase(
      name: 'Daily targets missing details',
      screen: const DailyTargetsScreen(
        initialProfile: Profile(
          goal: ProfileGoal.loseFat,
          onboardingCompleted: true,
        ),
      ),
      overrides: [
        profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
      ],
    ),
    _OrangeLookCase(
      name: 'Daily targets calculate error',
      screen: const DailyTargetsScreen(
        initialProfile: Profile(
          gender: Gender.male,
          age: 30,
          heightCm: 180,
          weightKg: 80,
          activityLevel: ProfileActivityLevel.moderatelyActive,
          goal: ProfileGoal.loseFat,
          onboardingCompleted: true,
        ),
      ),
      overrides: [
        profileRepositoryProvider.overrideWithValue(
          _FailingPlanProfileRepo(
            const Profile(
              gender: Gender.male,
              age: 30,
              heightCm: 180,
              weightKg: 80,
              activityLevel: ProfileActivityLevel.moderatelyActive,
              goal: ProfileGoal.loseFat,
              onboardingCompleted: true,
            ),
            const ApiException.server(),
          ),
        ),
      ],
      interact: (tester) async {
        await tester.tap(find.text('Work out my targets'));
        await tester.pumpAndSettle();
        expect(find.text('Try again'), findsOneWidget);
      },
    ),
    _OrangeLookCase(
      name: 'Daily targets profile load error',
      screen: const DailyTargetsScreen(),
      overrides: [
        profileRepositoryProvider.overrideWithValue(
          FakeProfileRepository()..getError = const ApiException.offline(),
        ),
      ],
    ),
  ];

  group('Orange look check', () {
    for (final c in cases) {
      testWidgets(c.name, (tester) async {
        tester.view.physicalSize = const Size(412, 915);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: c.overrides,
            child: MaterialApp(theme: OrangeTheme.data, home: c.screen),
          ),
        );
        if (c.name == 'Splash screen') {
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 50));
        } else {
          await tester.pumpAndSettle();
        }

        if (c.interact != null) {
          await c.interact!(tester);
        }

        final violations = findOrangeLookViolations(tester);
        expect(
          violations,
          isEmpty,
          reason:
              '${c.name} had old palette or Manrope violations:\n'
              '${violations.join('\n')}',
        );

        final filledButtons = findFilledOrangeButtons(tester);
        expect(
          filledButtons.length,
          lessThanOrEqualTo(1),
          reason:
              '${c.name} showed more than one filled orange button:\n'
              '${filledButtons.join('\n')}',
        );
      });
    }
  });

  group('Orange look: shared parts and tabs', () {
    testWidgets('Nutrition over-budget day shows no red anywhere', (
      tester,
    ) async {
      final overSummary = DailySummary(
        date: '2026-12-14',
        targets: const MealTargets(
          dailyCalorieTarget: 2000,
          dailyProteinTargetG: 150,
          dailyCarbsTargetG: 200,
          dailyFatTargetG: 65,
        ),
        consumed: const MealConsumed(
          calories: 2450,
          proteinG: 160,
          carbsG: 240,
          fatG: 80,
          fiberG: 20,
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: nutritionOverrides(
            meals: [sampleMeal],
            summary: overSummary,
          ),
          child: MaterialApp(
            theme: OrangeTheme.data,
            home: const NutritionTrackingScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('450 kcal over'), findsOneWidget);
      final redFound = <String>[];
      final errorRgb = OrangeColors.error.toARGB32() & 0x00FFFFFF;
      final errorContainerRgb =
          OrangeColors.errorContainer.toARGB32() & 0x00FFFFFF;
      for (final element in tester.allElements) {
        final w = element.widget;
        Color? c;
        if (w is Text) c = w.style?.color;
        if (w is Icon) c = w.color;
        if (w is Container && w.decoration is BoxDecoration) {
          c = (w.decoration! as BoxDecoration).color;
        }
        if (w is LinearProgressIndicator &&
            w.valueColor is AlwaysStoppedAnimation<Color?>) {
          c = (w.valueColor! as AlwaysStoppedAnimation<Color?>).value;
        }
        if (c != null && c.a > 0) {
          final rgb = c.toARGB32() & 0x00FFFFFF;
          if (rgb == errorRgb || rgb == errorContainerRgb) {
            redFound.add('${w.runtimeType}: $c');
          }
        }
      }
      expect(redFound, isEmpty);
      expect(findOrangeLookViolations(tester), isEmpty);
    });

    testWidgets('Workouts resumable card is the orange block', (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: workoutsOverrides(
            routines: const [sampleRoutine],
            active: activeSession,
          ),
          child: MaterialApp(
            theme: OrangeTheme.data,
            home: const WorkoutsRoutinesScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final titleText = tester.widget<Text>(find.text('Resume workout'));
      expect(titleText.style?.color, OrangeColors.onAccent);
      final cardMaterial = tester.widget<Material>(
        find
            .ancestor(
              of: find.text('Resume workout'),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(cardMaterial.color, OrangeColors.accent);
    });

    testWidgets(
      'Workouts unresumable card (deleted routine) is a card with red message',
      (tester) async {
        final orphanSession = WorkoutSession(
          id: 's-orphan',
          routineId: 'missing-r',
          startTime: DateTime.utc(2026, 12, 14, 11),
          status: 'in_progress',
          localDate: '2026-12-14',
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: workoutsOverrides(
              routines: const [sampleRoutine],
              active: orphanSession,
            ),
            child: MaterialApp(
              theme: OrangeTheme.data,
              home: const WorkoutsRoutinesScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final msgFinder = find.text(
          "This workout's routine was deleted. You can discard it.",
        );
        expect(msgFinder, findsOneWidget);
        final msgText = tester.widget<Text>(msgFinder);
        expect(msgText.style?.color, OrangeColors.error);

        final box = tester.widget<Container>(
          find
              .ancestor(
                of: msgFinder,
                matching: find.byWidgetPredicate(
                  (w) =>
                      w is Container &&
                      w.decoration is BoxDecoration &&
                      (w.decoration! as BoxDecoration).color != null,
                ),
              )
              .first,
        );
        expect((box.decoration! as BoxDecoration).color, OrangeColors.card);
        expect(findOrangeLookViolations(tester), isEmpty);
      },
    );

    testWidgets(
      'Workouts unresumable card (routines failed) is a card with red message',
      (tester) async {
        final routineRepo = _MockRoutineRepo();
        final workoutRepo = _MockWorkoutRepo();
        when(() => routineRepo.list()).thenThrow(Exception('boom'));
        when(() => workoutRepo.active()).thenAnswer((_) async => activeSession);
        when(() => workoutRepo.calendar(any())).thenAnswer((_) async => []);

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              routineRepositoryProvider.overrideWithValue(routineRepo),
              workoutRepositoryProvider.overrideWithValue(workoutRepo),
              profileRepositoryProvider.overrideWithValue(
                FakeProfileRepository(),
              ),
              workoutsClockProvider.overrideWithValue(() => fixedNow),
            ],
            child: MaterialApp(
              theme: OrangeTheme.data,
              home: const WorkoutsRoutinesScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final msgFinder = find.text("Couldn't load your routines. Try again");
        expect(msgFinder, findsOneWidget);
        expect(tester.widget<Text>(msgFinder).style?.color, OrangeColors.error);

        final box = tester.widget<Container>(
          find
              .ancestor(
                of: msgFinder,
                matching: find.byWidgetPredicate(
                  (w) =>
                      w is Container &&
                      w.decoration is BoxDecoration &&
                      (w.decoration! as BoxDecoration).color != null,
                ),
              )
              .first,
        );
        expect((box.decoration! as BoxDecoration).color, OrangeColors.card);
        expect(findOrangeLookViolations(tester), isEmpty);
      },
    );
  });

  group('Orange look: profile, reviews and forms', () {
    testWidgets(
      'Meal form shows a check mark only on the selected meal type chip',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: mealFormOverrides(),
            child: MaterialApp(
              theme: OrangeTheme.data,
              home: MealFormScreen(
                args: MealFormArgs(mode: MealFormMode.add, date: fixedNow),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // fixedNow is 12:30, so lunch is initially selected.
        for (final type in MealType.values) {
          final chip = find.byKey(Key('meal-type-${type.wire}'));
          final check = find.descendant(
            of: chip,
            matching: find.byIcon(Icons.check),
          );
          expect(
            check,
            type == MealType.lunch ? findsOneWidget : findsNothing,
            reason:
                'Initially only lunch should show a check (checking ${type.wire})',
          );
        }

        // Selecting breakfast moves the check mark there only.
        final breakfastChip = find.byKey(const Key('meal-type-breakfast'));
        await tester.ensureVisible(breakfastChip);
        await tester.tap(breakfastChip);
        await tester.pumpAndSettle();

        for (final type in MealType.values) {
          final chip = find.byKey(Key('meal-type-${type.wire}'));
          final check = find.descendant(
            of: chip,
            matching: find.byIcon(Icons.check),
          );
          expect(
            check,
            type == MealType.breakfast ? findsOneWidget : findsNothing,
            reason:
                'After tapping breakfast only breakfast should show a check (checking ${type.wire})',
          );
        }
      },
    );

    testWidgets(
      'Workout feedback with sets logged shows no error color anywhere',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              workoutRepositoryProvider.overrideWithValue(_MockWorkoutRepo()),
            ],
            child: MaterialApp(
              theme: OrangeTheme.data,
              home: WorkoutFeedbackScreen(finishResult: sampleFinishResult),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final errorColors = findErrorColorUsages(tester);
        expect(
          errorColors,
          isEmpty,
          reason:
              'WorkoutFeedbackScreen with sets logged must not use error color:\n'
              '${errorColors.join('\n')}',
        );
      },
    );

    testWidgets(
      'Workout feedback with no sets uses red destructive style on Discard workout',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              workoutRepositoryProvider.overrideWithValue(_MockWorkoutRepo()),
            ],
            child: MaterialApp(
              theme: OrangeTheme.data,
              home: WorkoutFeedbackScreen(finishResult: zeroSetsFinishResult),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final discardFinder = find.widgetWithText(
          ElevatedButton,
          'Discard workout',
        );
        expect(discardFinder, findsOneWidget);

        final button = tester.widget<ElevatedButton>(discardFinder);
        const states = <WidgetState>{};
        expect(
          button.style?.backgroundColor?.resolve(states),
          OrangeColors.errorContainer,
        );
        expect(
          button.style?.foregroundColor?.resolve(states),
          OrangeColors.error,
        );

        final material = tester.widget<Material>(
          find
              .descendant(of: discardFinder, matching: find.byType(Material))
              .first,
        );
        expect(material.color, OrangeColors.errorContainer);
      },
    );
  });

  group('Orange look: sign-in and setup', () {
    List<String> findGradients(WidgetTester tester) {
      final found = <String>[];
      for (final element in tester.allElements) {
        final w = element.widget;
        if (w is Container && w.decoration is BoxDecoration) {
          final d = w.decoration! as BoxDecoration;
          if (d.gradient != null) {
            found.add('Container: ${d.gradient.runtimeType}');
          }
        } else if (w is DecoratedBox && w.decoration is BoxDecoration) {
          final d = w.decoration as BoxDecoration;
          if (d.gradient != null) {
            found.add('DecoratedBox: ${d.gradient.runtimeType}');
          }
        }
      }
      return found;
    }

    List<String> findLargeOrangeBlocks(WidgetTester tester) {
      final accentRgb = OrangeColors.accent.toARGB32() & 0x00FFFFFF;
      final found = <String>[];
      for (final element in tester.allElements) {
        final w = element.widget;
        if (element.findAncestorWidgetOfExactType<KineticButton>() != null) {
          continue;
        }
        Color? color;
        if (w is Container && w.decoration is BoxDecoration) {
          color = (w.decoration! as BoxDecoration).color;
        } else if (w is Material) {
          color = w.color;
        }
        if (color != null &&
            color.a > 0 &&
            (color.toARGB32() & 0x00FFFFFF) == accentRgb) {
          final box = element.renderObject;
          if (box is RenderBox && box.size.width > 72 && box.size.height > 24) {
            found.add('${w.runtimeType}(${box.size.width}x${box.size.height})');
          }
        }
      }
      return found;
    }

    testWidgets(
      'SplashScreen uses solid accent mark, no gradient, no orange block',
      (tester) async {
        await tester.pumpWidget(const MaterialApp(home: SplashScreen()));
        await tester.pump();

        expect(findGradients(tester), isEmpty);
        expect(findLargeOrangeBlocks(tester), isEmpty);

        final icon = tester.widget<Icon>(find.byIcon(Icons.route_outlined));
        expect(icon.color, OrangeColors.onAccent);

        final markContainer = tester.widget<Container>(
          find
              .ancestor(
                of: find.byIcon(Icons.route_outlined),
                matching: find.byType(Container),
              )
              .first,
        );
        final markDecoration = markContainer.decoration! as BoxDecoration;
        expect(markDecoration.gradient, isNull);
        expect(markDecoration.color, OrangeColors.accent);
      },
    );

    testWidgets(
      'WelcomeScreen uses solid accent mark, display font headline, sentence case, no gradient',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            child: MaterialApp(
              theme: OrangeTheme.data,
              home: const WelcomeScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(findGradients(tester), isEmpty);
        expect(findLargeOrangeBlocks(tester), isEmpty);

        final icon = tester.widget<Icon>(find.byIcon(Icons.route_outlined));
        expect(icon.color, OrangeColors.onAccent);

        final markContainer = tester.widget<Container>(
          find
              .ancestor(
                of: find.byIcon(Icons.route_outlined),
                matching: find.byType(Container),
              )
              .first,
        );
        final markDecoration = markContainer.decoration! as BoxDecoration;
        expect(markDecoration.gradient, isNull);
        expect(markDecoration.color, OrangeColors.accent);

        final headline = tester.widget<Text>(find.text('Track your workouts'));
        expect(
          headline.style?.fontFamily?.toLowerCase(),
          contains('bricolagegrotesque'),
        );

        expect(find.text('Get started'), findsOneWidget);
        expect(find.text('Sign in'), findsOneWidget);
        expect(find.text('Get Started'), findsNothing);
        expect(find.text('Sign In'), findsNothing);
      },
    );

    testWidgets('Sign in, sign up and confirm email use sentence case', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_SignedOutAuthRepo()),
          ],
          child: MaterialApp(
            theme: OrangeTheme.data,
            home: const SignInScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Welcome back'), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);
      expect(find.text('Sign up'), findsOneWidget);
      expect(findLargeOrangeBlocks(tester), isEmpty);

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(_SignedOutAuthRepo()),
          ],
          child: MaterialApp(
            theme: OrangeTheme.data,
            home: const SignUpScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Confirm password'), findsOneWidget);
      expect(find.text('Sign up'), findsOneWidget);
      expect(find.text('Sign in'), findsOneWidget);
      expect(findLargeOrangeBlocks(tester), isEmpty);

      await tester.pumpWidget(
        MaterialApp(
          theme: OrangeTheme.data,
          home: const ConfirmEmailScreen(email: 'a@example.com'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Check your email'), findsOneWidget);
      expect(findLargeOrangeBlocks(tester), isEmpty);
    });

    testWidgets(
      'Onboarding step bar uses accent on neutral track with screen reader text',
      (tester) async {
        final handle = tester.ensureSemantics();
        try {
          await tester.pumpWidget(
            ProviderScope(
              overrides: [
                profileRepositoryProvider.overrideWithValue(
                  FakeProfileRepository(),
                ),
              ],
              child: MaterialApp(
                theme: OrangeTheme.data,
                home: const AppPurposeScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          expect(find.bySemanticsLabel('Step 2 of 3'), findsOneWidget);

          final barContainers = tester.widgetList<Container>(
            find.byWidgetPredicate(
              (w) =>
                  w is Container &&
                  w.decoration is BoxDecoration &&
                  (w.decoration! as BoxDecoration).borderRadius ==
                      BorderRadius.circular(3),
            ),
          );
          final barColors = barContainers
              .map((c) => (c.decoration! as BoxDecoration).color)
              .toList();
          expect(barColors, [
            OrangeColors.accent,
            OrangeColors.accent,
            OrangeColors.raised,
          ]);
          expect(findLargeOrangeBlocks(tester), isEmpty);
        } finally {
          handle.dispose();
        }
      },
    );

    testWidgets(
      'GoalDetailsScreen selected choice shows check icon in addition to color',
      (tester) async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              profileRepositoryProvider.overrideWithValue(
                FakeProfileRepository(),
              ),
            ],
            child: MaterialApp(
              theme: OrangeTheme.data,
              home: const GoalDetailsScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(Icons.check_circle), findsNothing);
        await tester.tap(find.text('Lose fat'));
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.check_circle), findsOneWidget);
      },
    );
  });
}
