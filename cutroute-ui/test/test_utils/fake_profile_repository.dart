import 'dart:async';
import 'package:cutroute/features/profile/profile_models.dart';
import 'package:cutroute/features/profile/profile_repository.dart';

/// In-memory [ProfileRepository] that records every update it receives.
class FakeProfileRepository implements ProfileRepository {
  Profile profile;

  /// Every map passed to [update], in order.
  final List<Map<String, dynamic>> updates = [];

  /// When set, [update] throws this after recording the call.
  Object? updateError;

  /// When set, [get] throws this.
  Object? getError;

  /// When set, [calculatePlan] throws this.
  Object? calculatePlanError;

  /// When set, [update] waits for it before finishing (to test loading).
  Completer<void>? updateGate;

  /// When set, [calculatePlan] waits for it before finishing.
  Completer<void>? calculatePlanGate;

  int getCount = 0;
  int calculatePlanCount = 0;

  FakeProfileRepository([this.profile = const Profile()]);

  @override
  Future<Profile> get() async {
    getCount++;
    final error = getError;
    if (error != null) throw error;
    return profile;
  }

  @override
  Future<Profile> update(Map<String, dynamic> fields) async {
    updates.add(Map<String, dynamic>.of(fields));
    final gate = updateGate;
    if (gate != null) await gate.future;
    final error = updateError;
    if (error != null) throw error;
    final clearTargets = fields.containsKey('goal') && fields['goal'] == null;
    profile = Profile(
      email: profile.email,
      gender: fields.containsKey('gender')
          ? Gender.fromWire(fields['gender'])
          : profile.gender,
      age: fields.containsKey('age')
          ? (fields['age'] as num?)?.toInt()
          : profile.age,
      heightCm: fields.containsKey('height_cm')
          ? (fields['height_cm'] as num?)?.toDouble()
          : profile.heightCm,
      weightKg: fields.containsKey('weight_kg')
          ? (fields['weight_kg'] as num?)?.toDouble()
          : profile.weightKg,
      goal: fields.containsKey('goal')
          ? ProfileGoal.fromWire(fields['goal'])
          : profile.goal,
      targetWeightKg: fields.containsKey('target_weight_kg')
          ? (fields['target_weight_kg'] as num?)?.toDouble()
          : profile.targetWeightKg,
      activityLevel: fields.containsKey('activity_level')
          ? ProfileActivityLevel.fromWire(fields['activity_level'])
          : profile.activityLevel,
      weeklyRateKg: fields.containsKey('weekly_rate_kg')
          ? (fields['weekly_rate_kg'] as num?)?.toDouble()
          : profile.weeklyRateKg,
      maintenanceCalories: clearTargets ? null : profile.maintenanceCalories,
      dailyCalorieTarget: clearTargets ? null : profile.dailyCalorieTarget,
      dailyProteinTargetG: clearTargets ? null : profile.dailyProteinTargetG,
      dailyCarbsTargetG: clearTargets ? null : profile.dailyCarbsTargetG,
      dailyFatTargetG: clearTargets ? null : profile.dailyFatTargetG,
      floorApplied: clearTargets ? null : profile.floorApplied,
      onboardingCompleted: fields.containsKey('onboarding_completed')
          ? fields['onboarding_completed'] == true
          : profile.onboardingCompleted,
    );
    return profile;
  }

  @override
  Future<Profile> calculatePlan() async {
    calculatePlanCount++;
    final gate = calculatePlanGate;
    if (gate != null) await gate.future;
    final error = calculatePlanError;
    if (error != null) throw error;
    profile = Profile(
      email: profile.email,
      gender: profile.gender,
      age: profile.age,
      heightCm: profile.heightCm,
      weightKg: profile.weightKg,
      goal: profile.goal,
      targetWeightKg: profile.targetWeightKg,
      activityLevel: profile.activityLevel,
      weeklyRateKg: profile.weeklyRateKg,
      maintenanceCalories: profile.maintenanceCalories ?? 2310,
      dailyCalorieTarget: profile.dailyCalorieTarget ?? 1810,
      dailyProteinTargetG: profile.dailyProteinTargetG ?? 160,
      dailyCarbsTargetG: profile.dailyCarbsTargetG ?? 180,
      dailyFatTargetG: profile.dailyFatTargetG ?? 50,
      floorApplied: profile.floorApplied ?? false,
      onboardingCompleted: profile.onboardingCompleted,
    );
    return profile;
  }
}
