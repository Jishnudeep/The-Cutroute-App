import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/api/api_client.dart';
import 'package:cutroute/features/profile/profile_models.dart';
import 'package:cutroute/features/profile/profile_repository.dart';

class _MockApiClient extends Mock implements ApiClient {}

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
}
