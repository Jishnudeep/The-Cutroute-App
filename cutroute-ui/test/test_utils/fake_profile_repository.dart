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

  /// When set, [update] waits for it before finishing (to test loading).
  Completer<void>? updateGate;

  int getCount = 0;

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
    return profile;
  }
}
