import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api_client.dart';
import '../../core/api/api_exception.dart';
import '../auth/auth_controller.dart';
import '../nutrition/nutrition_providers.dart';
import 'profile_models.dart';

abstract class ProfileRepository {
  Future<Profile> get();

  /// Sends only the fields in [fields] (the server applies just those).
  /// Keys are the wire names, for example `weight_kg`.
  Future<Profile> update(Map<String, dynamic> fields);

  /// Asks the server to work out daily calorie and macro targets from the
  /// saved profile.
  Future<Profile> calculatePlan();
}

class DefaultProfileRepository implements ProfileRepository {
  final ApiClient _client;

  DefaultProfileRepository({required ApiClient client}) : _client = client;

  @override
  Future<Profile> get() async {
    final res = await _client.getJson('/api/profiles/me');
    return Profile.fromJson(res);
  }

  @override
  Future<Profile> update(Map<String, dynamic> fields) async {
    final res = await _client.putJson('/api/profiles/me', fields);
    return Profile.fromJson(res);
  }

  @override
  Future<Profile> calculatePlan() async {
    final res = await _client.postJson('/api/profiles/me/calculate-plan', null);
    return Profile.fromJson(res);
  }
}

final profileRepositoryProvider = Provider<ProfileRepository>((ref) {
  return DefaultProfileRepository(client: ref.watch(apiClientProvider));
});

/// The signed-in user's saved profile. Loads again each time it is watched
/// afresh, and does not retry on its own: screens show their own Try again.
final profileProvider = FutureProvider.autoDispose<Profile>(
  (ref) => ref.watch(profileRepositoryProvider).get(),
  retry: (retryCount, error) => null,
);

class ProfilePlanState {
  final bool isCalculating;
  final Profile? lastCalculatedProfile;
  final Object? error;
  final bool canRetry;

  const ProfilePlanState({
    this.isCalculating = false,
    this.lastCalculatedProfile,
    this.error,
    this.canRetry = false,
  });
}

class ProfilePlanController extends Notifier<ProfilePlanState> {
  bool _active = false;
  int _buildGen = 0;

  bool get _isMounted => ref.mounted && _active;

  @override
  ProfilePlanState build() {
    final gen = ++_buildGen;
    _active = true;
    ref.onDispose(() {
      if (_buildGen == gen) {
        _active = false;
      }
    });
    return const ProfilePlanState();
  }

  Future<void> calculatePlan() async {
    if (!_isMounted ||
        state.isCalculating ||
        ref.read(authControllerProvider) == AuthState.signedOut) {
      return;
    }
    final repo = ref.read(profileRepositoryProvider);
    state = ProfilePlanState(
      isCalculating: true,
      lastCalculatedProfile: state.lastCalculatedProfile,
    );
    try {
      final result = await repo.calculatePlan();
      if (!_isMounted ||
          ref.read(authControllerProvider) == AuthState.signedOut) {
        return;
      }
      state = ProfilePlanState(
        isCalculating: false,
        lastCalculatedProfile: result,
      );
      ref.invalidate(profileProvider);
      ref.invalidate(nutritionDayControllerProvider);
    } catch (e) {
      debugPrint('Calculate plan failed: $e');
      if (!_isMounted ||
          ref.read(authControllerProvider) == AuthState.signedOut) {
        return;
      }
      final isRefused = e is ApiException && e.statusCode == 422;
      state = ProfilePlanState(
        isCalculating: false,
        lastCalculatedProfile: state.lastCalculatedProfile,
        error: e,
        canRetry: !isRefused,
      );
    }
  }

  void recordCalculatedPlan(Profile profile) {
    if (!_isMounted ||
        ref.read(authControllerProvider) == AuthState.signedOut) {
      return;
    }
    state = ProfilePlanState(
      isCalculating: false,
      lastCalculatedProfile: profile,
    );
  }

  void clearError() {
    if (!_isMounted ||
        ref.read(authControllerProvider) == AuthState.signedOut) {
      return;
    }
    if (state.error == null && !state.canRetry) return;
    state = ProfilePlanState(
      isCalculating: state.isCalculating,
      lastCalculatedProfile: state.lastCalculatedProfile,
    );
  }

  void clear() {
    if (!_isMounted) return;
    state = const ProfilePlanState();
  }
}

final profilePlanControllerProvider =
    NotifierProvider<ProfilePlanController, ProfilePlanState>(
      ProfilePlanController.new,
    );
