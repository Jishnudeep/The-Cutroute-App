import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'weight_models.dart';
import 'weight_repository.dart';

typedef WeightClock = DateTime Function();

/// Injectable local clock for weight day labels, range filtering, and saving.
final weightClockProvider = Provider<WeightClock>((ref) => DateTime.now);

final weightTrendProvider = FutureProvider.autoDispose<WeightTrend>(
  (ref) => ref.watch(weightRepositoryProvider).getTrend(),
  retry: (_, _) => null,
);

final latestWeightLogProvider = FutureProvider.autoDispose<WeightLogEntry?>(
  (ref) => ref.watch(weightRepositoryProvider).getLatest(),
  retry: (_, _) => null,
);

/// Covers today and the 29 selectable past days on Today (plus 1-day slack).
final weightHistoryProvider = FutureProvider.autoDispose<List<WeightLogEntry>>(
  (ref) => ref.watch(weightRepositoryProvider).listHistory(days: 31),
  retry: (_, _) => null,
);
