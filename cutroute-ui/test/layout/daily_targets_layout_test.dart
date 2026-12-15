import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/api/api_exception.dart';
import 'package:cutroute/features/auth/auth_repository.dart';
import 'package:cutroute/features/profile/onboarding_widgets.dart';
import 'package:cutroute/features/profile/profile_models.dart';
import 'package:cutroute/features/profile/profile_repository.dart';
import 'package:cutroute/core/api/token_store.dart';
import 'package:cutroute/screens/daily_targets_screen.dart';
import 'package:cutroute/screens/profile_screen.dart';
import 'package:cutroute/screens/your_details_screen.dart';
import '../test_utils/fake_profile_repository.dart';
import '../test_utils/layout_harness.dart';

class _FakeAuthRepository implements AuthRepository {
  @override
  TokenStore get tokenStore => InMemoryTokenStore();

  @override
  Future<RestoreResult> restore() async => RestoreResult.signedIn;

  @override
  Future<void> signIn(String email, String password) async {}

  @override
  Future<void> signOut() async {}

  @override
  Future<AuthResult> signUp(String email, String password) async =>
      const SignedUp(userId: 'u1', email: 'a@example.com');
}

void main() {
  const scales = [1.0, 1.3, 2.0];
  late FakeProfileRepository profileRepo;

  const fullTargetsProfile = Profile(
    email: 'a@example.com',
    gender: Gender.male,
    age: 30,
    heightCm: 180,
    weightKg: 80,
    activityLevel: ProfileActivityLevel.moderatelyActive,
    goal: ProfileGoal.loseFat,
    targetWeightKg: 74,
    maintenanceCalories: 2310,
    dailyCalorieTarget: 1500,
    dailyProteinTargetG: 160,
    dailyCarbsTargetG: 140,
    dailyFatTargetG: 42,
    floorApplied: true,
    onboardingCompleted: true,
  );

  const missingDetailsProfile = Profile(
    email: 'a@example.com',
    goal: ProfileGoal.loseFat,
    onboardingCompleted: true,
  );

  setUp(() {
    profileRepo = FakeProfileRepository(fullTargetsProfile);
  });

  List<Override> overrides() => [
    authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
    profileRepositoryProvider.overrideWithValue(profileRepo),
  ];

  Finder tapAreaOf(String label) =>
      find.ancestor(of: find.text(label), matching: find.byType(InkWell)).first;

  group('DailyTargetsScreen (360x640)', () {
    for (final scale in scales) {
      testWidgets('with targets and floor note holds at ${scale}x', (
        tester,
      ) async {
        await pumpAtScale(
          tester,
          const DailyTargetsScreen(initialProfile: fullTargetsProfile),
          textScale: scale,
          overrides: overrides(),
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expectMinTapTarget(tester, tapAreaOf('Start tracking'));
      });

      testWidgets('with missing details holds at ${scale}x', (tester) async {
        await pumpAtScale(
          tester,
          const DailyTargetsScreen(initialProfile: missingDetailsProfile),
          textScale: scale,
          overrides: overrides(),
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expectMinTapTarget(tester, tapAreaOf('Add details'));
        expectMinTapTarget(tester, tapAreaOf('Not now'));
      });
    }
  });

  group('YourDetailsScreen (360x640)', () {
    for (final scale in scales) {
      testWidgets('holds at ${scale}x with 48 dp targets', (tester) async {
        await pumpAtScale(
          tester,
          const YourDetailsScreen(),
          textScale: scale,
          overrides: overrides(),
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expectMinTapTarget(tester, find.byType(ChoiceTile));
        expectMinTapTarget(tester, find.byType(TextField), 48);
        expectMinTapTarget(tester, tapAreaOf('Save'));
      });
    }
  });

  group('ProfileScreen (360x640)', () {
    for (final scale in scales) {
      testWidgets('with targets holds at ${scale}x and 48 dp buttons', (
        tester,
      ) async {
        await pumpAtScale(
          tester,
          const ProfileScreen(),
          textScale: scale,
          overrides: overrides(),
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expectMinTapTarget(tester, tapAreaOf('Work out again'));
        expectMinTapTarget(tester, tapAreaOf('Change my details'));
        expectMinTapTarget(tester, tapAreaOf('Sign out'));
      });

      testWidgets('on error holds at ${scale}x with Sign out usable', (
        tester,
      ) async {
        profileRepo.getError = const ApiException.offline();
        await pumpAtScale(
          tester,
          const ProfileScreen(),
          textScale: scale,
          overrides: overrides(),
        );
        await tester.pumpAndSettle();

        expectNoOverflow(tester);
        expectMinTapTarget(
          tester,
          find.widgetWithText(TextButton, 'Try again'),
        );
        expectMinTapTarget(tester, tapAreaOf('Sign out'));
      });
    }

    testWidgets('while loading holds at 2.0x with Sign out visible', (
      tester,
    ) async {
      final gate = Completer<Profile>();
      final loadingRepo = _SlowGetProfileRepository(gate.future);
      await pumpAtScale(
        tester,
        const ProfileScreen(),
        textScale: 2.0,
        overrides: [
          authRepositoryProvider.overrideWithValue(_FakeAuthRepository()),
          profileRepositoryProvider.overrideWithValue(loadingRepo),
        ],
      );
      await tester.pump();

      expectNoOverflow(tester);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expectMinTapTarget(tester, tapAreaOf('Sign out'));
    });
  });
}

class _SlowGetProfileRepository extends FakeProfileRepository {
  final Future<Profile> _future;
  _SlowGetProfileRepository(this._future);

  @override
  Future<Profile> get() => _future;
}
