import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/screens/app_purpose_screen.dart';
import 'package:cutroute/screens/goal_details_screen.dart';
import 'package:cutroute/screens/onboarding_screen.dart';
import 'package:cutroute/screens/sign_in_screen.dart';
import 'package:cutroute/screens/sign_up_screen.dart';
import 'package:cutroute/screens/welcome_screen.dart';
import '../test_utils/fake_profile_repository.dart';
import '../test_utils/layout_harness.dart';

/// Jargon and slogans that must not reach a first-time user.
const _forbidden = [
  'atelier',
  'kinetic',
  'basal metabolic',
  'elite',
  'plateau',
  'define the line',
  'caloric deficit',
  // Related leftovers from the same screens.
  'obsidian',
  'thermogenesis',
  'macronutrient',
  'calibrate',
  'aggressive',
];

/// Everything a person can read on screen: Text, rich text, hints, tooltips.
List<String> _visibleStrings(WidgetTester tester) {
  final out = <String>[];
  for (final text in tester.widgetList<Text>(find.byType(Text))) {
    out.add(text.data ?? text.textSpan?.toPlainText() ?? '');
  }
  for (final field in tester.widgetList<TextField>(find.byType(TextField))) {
    final decoration = field.decoration;
    if (decoration != null) {
      out
        ..add(decoration.hintText ?? '')
        ..add(decoration.labelText ?? '');
    }
  }
  for (final button in tester.widgetList<IconButton>(find.byType(IconButton))) {
    out.add(button.tooltip ?? '');
  }
  return out;
}

void main() {
  final screens = <String, Widget>{
    'welcome': const WelcomeScreen(),
    'sign in': const SignInScreen(),
    'sign up': const SignUpScreen(),
    'onboarding step 1': const OnboardingScreen(),
    'onboarding step 2 (app purpose)': const AppPurposeScreen(),
    'onboarding step 3 (goal)': const GoalDetailsScreen(),
  };

  for (final entry in screens.entries) {
    testWidgets('${entry.key} uses no jargon or slogans', (tester) async {
      await pumpAtScale(
        tester,
        entry.value,
        overrides: <Override>[
          profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
        ],
      );
      await tester.pumpAndSettle();

      final strings = _visibleStrings(tester);
      expect(strings.where((s) => s.isNotEmpty), isNotEmpty);
      for (final s in strings) {
        for (final word in _forbidden) {
          expect(
            s.toLowerCase().contains(word),
            isFalse,
            reason: '"$word" found in "$s" on the ${entry.key} screen',
          );
        }
      }
    });
  }

  testWidgets('welcome says what the app does in plain words', (tester) async {
    await pumpAtScale(tester, const WelcomeScreen());
    await tester.pumpAndSettle();

    expect(find.text('Track your workouts'), findsOneWidget);
    expect(
      find.text('Log your sets and see how well you recover between sessions.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'sign in does not promise a nutrition tracker that is not built',
    (tester) async {
      await pumpAtScale(tester, const SignInScreen());
      await tester.pumpAndSettle();

      expect(
        find.textContaining('nutrition', findRichText: true),
        findsNothing,
      );
    },
  );

  testWidgets('sign up is headed "Create your account"', (tester) async {
    await pumpAtScale(tester, const SignUpScreen());
    await tester.pumpAndSettle();

    expect(find.text('Create your account'), findsOneWidget);
  });

  testWidgets('onboarding step 1 uses the agreed plain-language copy', (
    tester,
  ) async {
    await pumpAtScale(
      tester,
      const OnboardingScreen(),
      overrides: <Override>[
        profileRepositoryProvider.overrideWithValue(FakeProfileRepository()),
      ],
    );
    await tester.pumpAndSettle();

    expect(find.text('Tell us about you'), findsOneWidget);
    expect(
      find.text(
        'This helps us tailor CutRoute to you. You can change it later.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('profile settings'), findsNothing);
  });
}
