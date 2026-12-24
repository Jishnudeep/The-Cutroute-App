import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/core/widgets/kinetic_button.dart';
import 'package:cutroute/features/auth/auth_repository.dart';
import 'package:cutroute/features/profile/profile_models.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/screens/app_purpose_screen.dart';
import 'package:cutroute/screens/confirm_email_screen.dart';
import 'package:cutroute/screens/daily_targets_screen.dart';
import 'package:cutroute/screens/goal_details_screen.dart';
import 'package:cutroute/screens/onboarding_screen.dart';
import 'package:cutroute/screens/sign_in_screen.dart';
import 'package:cutroute/screens/sign_up_screen.dart';
import 'package:cutroute/screens/splash_screen.dart';
import 'package:cutroute/screens/welcome_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';

import '../test_utils/fake_profile_repository.dart';
import '../test_utils/layout_harness.dart';

class _StubAuthRepo implements AuthRepository {
  final Object? error;
  _StubAuthRepo({this.error});

  @override
  TokenStore get tokenStore => InMemoryTokenStore();

  @override
  Future<RestoreResult> restore() async => RestoreResult.signedOut;

  @override
  Future<void> signIn(String email, String password) async {
    if (error != null) throw error!;
  }

  @override
  Future<void> signOut() async {}

  @override
  Future<AuthResult> signUp(String email, String password) async {
    if (error != null) throw error!;
    return const ConfirmationRequired(email: 'alex@example.com');
  }
}

void _expectNoTruncatedText(WidgetTester tester, String contextLabel) {
  for (final element in find.byType(Text).evaluate()) {
    final textWidget = element.widget as Text;
    final label = textWidget.data ?? textWidget.textSpan?.toPlainText() ?? '';
    if (label.trim().isEmpty) continue;
    final render = element.renderObject;
    if (render is! RenderParagraph) continue;
    expect(
      render.didExceedMaxLines,
      isFalse,
      reason: '$contextLabel truncated "$label"',
    );
  }
}

void _expectNoMidWordBreak(WidgetTester tester, Finder finder) {
  expect(finder, findsOneWidget);
  final paragraph = tester.renderObject<RenderParagraph>(finder);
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
      final isWordSplit = prevChar.trim().isNotEmpty && char.trim().isNotEmpty;
      expect(
        isWordSplit,
        isFalse,
        reason: 'Mid-word break between "$prevChar" and "$char" in "$plain"',
      );
    }
    prevTop = top;
  }
}

Future<void> _expectActionReachable(WidgetTester tester, Finder finder) async {
  expect(finder, findsAtLeastNWidgets(1));
  await tester.ensureVisible(finder.first);
  await tester.pump();
  final rect = tester.getRect(finder.first);
  expect(rect.height, greaterThanOrEqualTo(48));
  expect(rect.bottom, lessThanOrEqualTo(640.5));
  expect(rect.top, greaterThanOrEqualTo(-0.5));
}

Future<void> _expectMinTapTargets(WidgetTester tester) async {
  // Check every interactive button widget and tappable InkWell/ListTile
  // regardless of scroll offset (androidTapTargetGuideline skips nodes
  // touching or scrolled past a viewport/scroll edge).
  final buttonTypes = <Type>[
    TextButton,
    ElevatedButton,
    OutlinedButton,
    FilledButton,
    IconButton,
    KineticButton,
  ];
  for (final type in buttonTypes) {
    final finder = find.byType(type);
    for (final element in finder.evaluate()) {
      final box = element.renderObject;
      if (box is! RenderBox || !box.hasSize) continue;
      final size = box.size;
      expect(
        size.width,
        greaterThanOrEqualTo(48.0),
        reason: '$type width ${size.width} < 48 dp (${element.widget})',
      );
      expect(
        size.height,
        greaterThanOrEqualTo(48.0),
        reason: '$type height ${size.height} < 48 dp (${element.widget})',
      );
    }
  }
  for (final element in find.byType(InkWell).evaluate()) {
    final inkWell = element.widget as InkWell;
    if (inkWell.onTap == null && inkWell.onLongPress == null) continue;
    // Skip internal ripple InkWells inside Material buttons/IconButtons whose
    // outer 48x48 tap targets are checked above.
    final insideCheckedButton = find
        .ancestor(
          of: find.byWidget(inkWell),
          matching: find.byWidgetPredicate(
            (w) => w is ButtonStyleButton || w is IconButton,
          ),
        )
        .evaluate()
        .isNotEmpty;
    if (insideCheckedButton) continue;
    final box = element.renderObject;
    if (box is! RenderBox || !box.hasSize) continue;
    final size = box.size;
    expect(
      size.width,
      greaterThanOrEqualTo(48.0),
      reason: 'InkWell width ${size.width} < 48 dp ($inkWell)',
    );
    expect(
      size.height,
      greaterThanOrEqualTo(48.0),
      reason: 'InkWell height ${size.height} < 48 dp ($inkWell)',
    );
  }
  final handle = tester.ensureSemantics();
  try {
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  } finally {
    handle.dispose();
  }
}

void main() {
  setUpAll(() async {
    await loadSdkFonts();
  });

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
    floorApplied: true,
    onboardingCompleted: true,
  );

  const missingDetailsProfile = Profile(
    email: 'alex@example.com',
    goal: ProfileGoal.loseFat,
    onboardingCompleted: true,
  );

  const scales = [1.0, 2.0];

  group('Sign-in and setup layout at 360x640', () {
    for (final scale in scales) {
      testWidgets('SplashScreen at ${scale}x', (tester) async {
        await pumpAtScale(tester, const SplashScreen(), textScale: scale);
        await tester.pump();
        expectNoOverflow(tester);
        _expectNoTruncatedText(tester, 'SplashScreen@${scale}x');
        if (scale == 1.0) await _expectMinTapTargets(tester);
      });

      testWidgets('WelcomeScreen at ${scale}x', (tester) async {
        await pumpAtScale(
          tester,
          const WelcomeScreen(),
          textScale: scale,
          overrides: [
            authRepositoryProvider.overrideWithValue(_StubAuthRepo()),
          ],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        _expectNoTruncatedText(tester, 'WelcomeScreen@${scale}x');
        _expectNoMidWordBreak(tester, find.text('Track your workouts'));
        await _expectActionReachable(tester, find.byType(KineticButton));
        if (scale == 1.0) await _expectMinTapTargets(tester);
      });

      testWidgets('SignInScreen at ${scale}x (incl. wrong password)', (
        tester,
      ) async {
        await pumpAtScale(
          tester,
          const SignInScreen(),
          textScale: scale,
          overrides: [
            authRepositoryProvider.overrideWithValue(
              _StubAuthRepo(
                error: const ApiException.unauthorized('Unauthorized'),
              ),
            ),
          ],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        _expectNoTruncatedText(tester, 'SignInScreen@${scale}x');
        await _expectActionReachable(tester, find.byType(KineticButton));
        if (scale == 1.0) await _expectMinTapTargets(tester);

        await tester.enterText(find.byType(TextField).at(0), 'a@example.com');
        await tester.enterText(find.byType(TextField).at(1), 'wrongpass');
        await tester.tap(find.byType(KineticButton));
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        _expectNoTruncatedText(tester, 'SignInScreen error@${scale}x');
        expect(find.text('Email or password is wrong.'), findsOneWidget);
        await _expectActionReachable(tester, find.byType(KineticButton));
        if (scale == 1.0) await _expectMinTapTargets(tester);
      });

      testWidgets('SignUpScreen at ${scale}x (incl. failed save)', (
        tester,
      ) async {
        await pumpAtScale(
          tester,
          const SignUpScreen(),
          textScale: scale,
          overrides: [
            authRepositoryProvider.overrideWithValue(
              _StubAuthRepo(error: const ApiException.server()),
            ),
          ],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        _expectNoTruncatedText(tester, 'SignUpScreen@${scale}x');
        await _expectActionReachable(tester, find.byType(KineticButton));
        if (scale == 1.0) await _expectMinTapTargets(tester);

        await tester.enterText(find.byType(TextField).at(0), 'a@example.com');
        await tester.enterText(find.byType(TextField).at(1), 'password123');
        await tester.enterText(find.byType(TextField).at(2), 'password123');
        await tester.ensureVisible(find.byType(KineticButton));
        await tester.tap(find.byType(KineticButton));
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        _expectNoTruncatedText(tester, 'SignUpScreen error@${scale}x');
        await _expectActionReachable(tester, find.byType(KineticButton));
        if (scale == 1.0) await _expectMinTapTargets(tester);
      });

      testWidgets('ConfirmEmailScreen at ${scale}x', (tester) async {
        await pumpAtScale(
          tester,
          const ConfirmEmailScreen(
            email: 'a.very.long.email.address@example-domain.com',
          ),
          textScale: scale,
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        _expectNoTruncatedText(tester, 'ConfirmEmailScreen@${scale}x');
        await _expectActionReachable(tester, find.byType(KineticButton));
        if (scale == 1.0) await _expectMinTapTargets(tester);
      });

      testWidgets('OnboardingScreen at ${scale}x (incl. failed save)', (
        tester,
      ) async {
        final repo = FakeProfileRepository()
          ..updateError = const ApiException.offline();
        await pumpAtScale(
          tester,
          const OnboardingScreen(),
          textScale: scale,
          overrides: <Override>[
            profileRepositoryProvider.overrideWithValue(repo),
          ],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        _expectNoTruncatedText(tester, 'OnboardingScreen@${scale}x');
        await _expectActionReachable(tester, find.byType(KineticButton));
        if (scale == 1.0) await _expectMinTapTargets(tester);

        await tester.enterText(find.byType(TextField).at(0), '30');
        await tester.ensureVisible(find.byType(KineticButton));
        await tester.tap(find.byType(KineticButton));
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        _expectNoTruncatedText(tester, 'OnboardingScreen error@${scale}x');
        await _expectActionReachable(tester, find.byType(KineticButton));
        if (scale == 1.0) await _expectMinTapTargets(tester);
      });

      testWidgets('AppPurposeScreen at ${scale}x (incl. failed save)', (
        tester,
      ) async {
        final repo = FakeProfileRepository()
          ..updateError = const ApiException.server();
        await pumpAtScale(
          tester,
          const AppPurposeScreen(),
          textScale: scale,
          overrides: <Override>[
            profileRepositoryProvider.overrideWithValue(repo),
          ],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        _expectNoTruncatedText(tester, 'AppPurposeScreen@${scale}x');
        final trackingCard = find
            .ancestor(
              of: find.text('Tracking only'),
              matching: find.byType(InkWell),
            )
            .first;
        await _expectActionReachable(tester, trackingCard);
        if (scale == 1.0) await _expectMinTapTargets(tester);

        await tester.tap(find.text('Tracking only'));
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        _expectNoTruncatedText(tester, 'AppPurposeScreen error@${scale}x');
        await _expectActionReachable(
          tester,
          find.widgetWithText(TextButton, 'Try again'),
        );
        if (scale == 1.0) await _expectMinTapTargets(tester);
      });

      testWidgets('GoalDetailsScreen at ${scale}x (incl. failed save)', (
        tester,
      ) async {
        final repo = FakeProfileRepository()
          ..updateError = const ApiException.server();
        await pumpAtScale(
          tester,
          const GoalDetailsScreen(),
          textScale: scale,
          overrides: <Override>[
            profileRepositoryProvider.overrideWithValue(repo),
          ],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        _expectNoTruncatedText(tester, 'GoalDetailsScreen@${scale}x');
        await _expectActionReachable(tester, find.byType(KineticButton));
        if (scale == 1.0) await _expectMinTapTargets(tester);

        await tester.ensureVisible(find.byType(KineticButton));
        await tester.tap(find.byType(KineticButton));
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        _expectNoTruncatedText(tester, 'GoalDetailsScreen error@${scale}x');
        await _expectActionReachable(tester, find.byType(KineticButton));
        if (scale == 1.0) await _expectMinTapTargets(tester);
      });

      testWidgets('DailyTargetsScreen with targets at ${scale}x', (
        tester,
      ) async {
        await pumpAtScale(
          tester,
          const DailyTargetsScreen(initialProfile: fullProfile),
          textScale: scale,
          overrides: <Override>[
            profileRepositoryProvider.overrideWithValue(
              FakeProfileRepository(fullProfile),
            ),
          ],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        _expectNoTruncatedText(tester, 'DailyTargetsScreen targets@${scale}x');
        await _expectActionReachable(tester, find.byType(KineticButton));
        if (scale == 1.0) await _expectMinTapTargets(tester);
      });

      testWidgets('DailyTargetsScreen missing details at ${scale}x', (
        tester,
      ) async {
        await pumpAtScale(
          tester,
          const DailyTargetsScreen(initialProfile: missingDetailsProfile),
          textScale: scale,
          overrides: <Override>[
            profileRepositoryProvider.overrideWithValue(
              FakeProfileRepository(missingDetailsProfile),
            ),
          ],
        );
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        _expectNoTruncatedText(tester, 'DailyTargetsScreen missing@${scale}x');
        await _expectActionReachable(
          tester,
          find.widgetWithText(KineticButton, 'Add details'),
        );
        if (scale == 1.0) await _expectMinTapTargets(tester);
      });
    }
  });
}
