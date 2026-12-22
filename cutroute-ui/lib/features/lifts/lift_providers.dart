import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'lift_models.dart';
import 'lift_repository.dart';

typedef LiftsClock = DateTime Function();

/// Clock provider for local day calculations; tests override this.
final liftsClockProvider = Provider<LiftsClock>((ref) => DateTime.now);

final liftHistoryProvider = FutureProvider.autoDispose
    .family<List<LiftHistoryPoint>, String>((ref, exerciseId) async {
      final repo = ref.watch(liftRepositoryProvider);
      return await repo.history(exerciseId, limit: 500);
    }, retry: (_, _) => null);

final liftsListProvider = FutureProvider.autoDispose<List<LiftListItem>>((
  ref,
) async {
  final repo = ref.watch(liftRepositoryProvider);
  return await repo.lifts();
}, retry: (_, _) => null);
