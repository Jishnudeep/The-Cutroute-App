import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/features/auth/auth_controller.dart';
import 'package:cutroute/features/profile/profile_models.dart';
import 'package:cutroute/features/profile/profile_repository.dart';

class _MockApiClient extends Mock implements ApiClient {}

class _FixedAuthController extends AuthController {
  final AuthState initial;
  _FixedAuthController(this.initial);

  @override
  AuthState build() => initial;
}

void main() {
  late _MockApiClient client;
  late DefaultProfileRepository repo;

  setUp(() {
    client = _MockApiClient();
    repo = DefaultProfileRepository(client: client);
  });

  test('get reads /api/profiles/me and parses the wire names', () async {
    when(() => client.getJson('/api/profiles/me')).thenAnswer(
      (_) async => {
        'id': 'u1',
        'email': 'a@b.c',
        'gender': 'female',
        'age': 31,
        'height_cm': 170,
        'weight_kg': 64.5,
        'goal': 'hypertrophy',
        'target_weight_kg': 68.0,
        'activity_level': 'very_active',
        'weekly_rate_kg': 0.25,
        'step_goal': 10000,
        'onboarding_completed': true,
      },
    );

    final profile = await repo.get();

    expect(profile.gender, Gender.female);
    expect(profile.age, 31);
    expect(profile.heightCm, 170.0);
    expect(profile.weightKg, 64.5);
    expect(profile.goal, ProfileGoal.hypertrophy);
    expect(profile.targetWeightKg, 68.0);
    expect(profile.activityLevel, ProfileActivityLevel.veryActive);
    expect(profile.weeklyRateKg, 0.25);
    expect(profile.stepGoal, 10000);
    expect(profile.withFloorApplied(true).stepGoal, 10000);
    expect(profile.onboardingCompleted, isTrue);
  });

  test('missing and null fields stay null', () async {
    when(() => client.getJson('/api/profiles/me')).thenAnswer(
      (_) async => {
        'id': 'u1',
        'weight_kg': null,
        'onboarding_completed': false,
      },
    );

    final profile = await repo.get();

    expect(profile.weightKg, isNull);
    expect(profile.targetWeightKg, isNull);
    expect(profile.gender, isNull);
    expect(profile.goal, isNull);
    expect(profile.stepGoal, isNull);
    expect(profile.onboardingCompleted, isFalse);
  });

  test('update PUTs exactly the fields given to /api/profiles/me', () async {
    final sent = <String, dynamic>{'weight_kg': 70.0, 'age': 40};
    when(
      () => client.putJson('/api/profiles/me', sent),
    ).thenAnswer((_) async => {'id': 'u1', 'weight_kg': 70.0, 'age': 40});

    final profile = await repo.update(sent);

    verify(() => client.putJson('/api/profiles/me', sent)).called(1);
    expect(profile.weightKg, 70.0);
    expect(profile.age, 40);
  });

  test(
    'calculatePlan POSTs /api/profiles/me/calculate-plan and parses targets and floorApplied',
    () async {
      when(
        () => client.postJson('/api/profiles/me/calculate-plan', null),
      ).thenAnswer(
        (_) async => {
          'id': 'u1',
          'email': 'a@b.c',
          'gender': 'male',
          'age': 30,
          'height_cm': 170,
          'weight_kg': 60.0,
          'activity_level': 'sedentary',
          'goal': 'lose_fat',
          'maintenance_calories': 1950,
          'daily_calorie_target': 1500,
          'daily_protein_target_g': 120,
          'daily_carbs_target_g': 160,
          'daily_fat_target_g': 41,
          'floor_applied': true,
          'onboarding_completed': true,
        },
      );

      final profile = await repo.calculatePlan();

      verify(
        () => client.postJson('/api/profiles/me/calculate-plan', null),
      ).called(1);
      expect(profile.maintenanceCalories, 1950);
      expect(profile.dailyCalorieTarget, 1500);
      expect(profile.dailyProteinTargetG, 120);
      expect(profile.dailyCarbsTargetG, 160);
      expect(profile.dailyFatTargetG, 41);
      expect(profile.floorApplied, isTrue);
      expect(profile.missingPlanDetails, isEmpty);
    },
  );

  test(
    'missingPlanDetails lists missing fields in server order and formats plain sentence',
    () {
      const empty = Profile();
      expect(empty.missingPlanDetails, [
        'gender',
        'age',
        'height',
        'weight',
        'activity level',
        'goal',
      ]);

      const partial = Profile(
        gender: Gender.female,
        weightKg: 60.0,
        activityLevel: ProfileActivityLevel.lightlyActive,
        goal: ProfileGoal.maintenance,
      );
      expect(partial.missingPlanDetails, ['age', 'height']);
      expect(
        formatMissingDetailsMessage(partial.missingPlanDetails),
        'To work out your daily targets we also need your age and height.',
      );

      const oneMissing = Profile(
        gender: Gender.male,
        age: 30,
        heightCm: 180,
        weightKg: 80,
        activityLevel: ProfileActivityLevel.moderatelyActive,
      );
      expect(
        formatMissingDetailsMessage(oneMissing.missingPlanDetails),
        'To work out your daily targets we also need your goal.',
      );
    },
  );

  test(
    'ProfilePlanController does not write state when signed out or invalidated',
    () {
      final signedOutContainer = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _FixedAuthController(AuthState.signedOut),
          ),
        ],
      );
      addTearDown(signedOutContainer.dispose);

      final signedOutNotifier = signedOutContainer.read(
        profilePlanControllerProvider.notifier,
      );
      signedOutNotifier.recordCalculatedPlan(
        const Profile(dailyCalorieTarget: 1500, floorApplied: true),
      );
      expect(
        signedOutContainer
            .read(profilePlanControllerProvider)
            .lastCalculatedProfile,
        isNull,
      );

      final signedInContainer = ProviderContainer(
        overrides: [
          authControllerProvider.overrideWith(
            () => _FixedAuthController(AuthState.signedIn),
          ),
        ],
      );
      addTearDown(signedInContainer.dispose);
      final staleNotifier = signedInContainer.read(
        profilePlanControllerProvider.notifier,
      );
      signedInContainer.invalidate(profilePlanControllerProvider);

      staleNotifier.recordCalculatedPlan(
        const Profile(dailyCalorieTarget: 1500, floorApplied: true),
      );
      expect(
        signedInContainer
            .read(profilePlanControllerProvider)
            .lastCalculatedProfile,
        isNull,
      );
    },
  );
}
