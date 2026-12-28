/// Pure dropset grouping and counting logic shared across workout models,
/// active workout, and history views.
library;

/// The most drops one main set can have, matching the server's limit.
const int maxDropsPerSet = 20;

/// The weight to offer for a drop after a row of [previousKg]: 80% of it,
/// rounded to the nearest 2.5 kg, always lower than the row before and never
/// below 0.
double suggestDropWeight(double previousKg) {
  if (previousKg <= 0) return 0;
  var next = (previousKg * 0.8 / 2.5).round() * 2.5;
  if (next >= previousKg) next -= 2.5;
  return next < 0 ? 0 : next;
}

/// Shared interface for logged, detail, previous, and lift history sets.
abstract interface class SetEntry {
  int get setNumber;
  int get dropIndex;
  int get reps;
  double get weightKg;
}

/// A main set (`dropIndex == 0`) paired with its drops, or an orphan drop whose
/// main set is missing ([main] is null and [drops] holds the orphan drop).
class DropsetGroup<T extends SetEntry> {
  final T? main;
  final List<T> drops;

  const DropsetGroup({required this.main, this.drops = const []});

  /// All rows in this group: the main set (if present) followed by its drops.
  List<T> get all => [?main, ...drops];

  int get setNumber => main?.setNumber ?? drops.first.setNumber;
}

/// Returns only the main sets (`dropIndex == 0`) from [sets], preserving order.
List<T> mainSetsOnly<T extends SetEntry>(Iterable<T> sets) => [
  for (final s in sets)
    if (s.dropIndex == 0) s,
];

/// Returns the number of main sets (`dropIndex == 0`) in [sets].
int countMainSets<T extends SetEntry>(Iterable<T> sets) {
  var count = 0;
  for (final s in sets) {
    if (s.dropIndex == 0) count++;
  }
  return count;
}

/// Groups [sets] into main sets plus their drops.
///
/// A drop belongs to a main set with the same exercise (when [exerciseIdOf] is
/// provided) and `setNumber`. When two main sets share that key (for example
/// an old routine containing the same exercise twice), the drop belongs to the
/// latest of those main sets logged at or before the drop (falling back to list
/// order when timestamps are missing). A drop whose main set is missing is
/// returned as its own entry (`main: null, drops: [drop]`) so it is never lost.
List<DropsetGroup<T>> groupDropsets<T extends SetEntry>(
  List<T> sets, {
  String Function(T set)? exerciseIdOf,
  DateTime? Function(T set)? loggedAtOf,
}) {
  final mains = <({int listIdx, DateTime? ts, T set})>[];
  final mainsByKey = <(String, int), List<int>>{};
  final dropsByMainPos = <List<({int listIdx, DateTime? ts, T set})>>[];
  final pendingDrops = <({int listIdx, DateTime? ts, T set})>[];

  (String, int) keyOf(T s) => (exerciseIdOf?.call(s) ?? '', s.setNumber);

  for (var i = 0; i < sets.length; i++) {
    final s = sets[i];
    final ts = loggedAtOf?.call(s)?.toUtc();
    if (s.dropIndex == 0) {
      final pos = mains.length;
      mains.add((listIdx: i, ts: ts, set: s));
      mainsByKey.putIfAbsent(keyOf(s), () => []).add(pos);
      dropsByMainPos.add([]);
    } else {
      pendingDrops.add((listIdx: i, ts: ts, set: s));
    }
  }

  final orphanDrops = <({int listIdx, T set})>[];

  for (final drop in pendingDrops) {
    final candidates = mainsByKey[keyOf(drop.set)];
    if (candidates == null || candidates.isEmpty) {
      orphanDrops.add((listIdx: drop.listIdx, set: drop.set));
      continue;
    }

    int chosenPos;
    if (candidates.length == 1) {
      chosenPos = candidates.first;
    } else if (drop.ts != null) {
      ({DateTime ts, int listIdx, int pos})? best;
      for (final pos in candidates) {
        final m = mains[pos];
        if (m.ts == null || m.ts!.isAfter(drop.ts!)) continue;
        if (best == null ||
            m.ts!.isAfter(best.ts) ||
            (m.ts!.isAtSameMomentAs(best.ts) && m.listIdx > best.listIdx)) {
          best = (ts: m.ts!, listIdx: m.listIdx, pos: pos);
        }
      }
      if (best != null) {
        chosenPos = best.pos;
      } else {
        int? earlierPos;
        for (final pos in candidates) {
          if (mains[pos].listIdx < drop.listIdx) earlierPos = pos;
        }
        chosenPos = earlierPos ?? candidates.first;
      }
    } else {
      int? earlierPos;
      for (final pos in candidates) {
        if (mains[pos].listIdx < drop.listIdx) earlierPos = pos;
      }
      chosenPos = earlierPos ?? candidates.first;
    }

    dropsByMainPos[chosenPos].add(drop);
  }

  final entries = <({int orderIdx, DropsetGroup<T> group})>[];

  for (var pos = 0; pos < mains.length; pos++) {
    final drops = dropsByMainPos[pos]
      ..sort((a, b) {
        final byDrop = a.set.dropIndex.compareTo(b.set.dropIndex);
        if (byDrop != 0) return byDrop;
        if (a.ts != null && b.ts != null) {
          final byTs = a.ts!.compareTo(b.ts!);
          if (byTs != 0) return byTs;
        } else if (a.ts != null) {
          return -1;
        } else if (b.ts != null) {
          return 1;
        }
        return a.listIdx.compareTo(b.listIdx);
      });
    entries.add((
      orderIdx: mains[pos].listIdx,
      group: DropsetGroup<T>(
        main: mains[pos].set,
        drops: [for (final d in drops) d.set],
      ),
    ));
  }

  for (final orphan in orphanDrops) {
    entries.add((
      orderIdx: orphan.listIdx,
      group: DropsetGroup<T>(main: null, drops: [orphan.set]),
    ));
  }

  entries.sort((a, b) => a.orderIdx.compareTo(b.orderIdx));
  return [for (final e in entries) e.group];
}
