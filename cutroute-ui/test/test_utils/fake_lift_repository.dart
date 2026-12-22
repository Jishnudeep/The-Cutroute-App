import 'package:cutroute/features/lifts/lift_models.dart';
import 'package:cutroute/features/lifts/lift_repository.dart';

/// Stub lift history repository returning no history for tests that exercise
/// workout logging without setting up lift charts.
class EmptyLiftRepository implements LiftRepository {
  const EmptyLiftRepository();

  @override
  Future<List<LiftHistoryPoint>> history(
    String exerciseId, {
    int limit = 500,
  }) async => const [];

  @override
  Future<List<LiftListItem>> lifts() async => const [];
}
