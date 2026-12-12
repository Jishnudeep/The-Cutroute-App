import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/api/api_client.dart';
import 'profile_models.dart';

abstract class ProfileRepository {
  Future<Profile> get();

  /// Sends only the fields in [fields] (the server applies just those).
  /// Keys are the wire names, for example `weight_kg`.
  Future<Profile> update(Map<String, dynamic> fields);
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
