/// Pure superset group logic shared by routines, drafts, and workouts.
///
/// Works on a plain list of `int?` group numbers so callers can use it
/// without depending on Flutter or feature-specific models.
library;

/// Normalizes [groups] so every unbroken run of two or more neighbouring
/// entries with the same non-null number stays a superset, every other entry
/// becomes `null`, and the surviving runs are renumbered 1, 2, 3 in order.
List<int?> normalizeSupersetGroups(List<int?> groups) {
  final result = List<int?>.filled(groups.length, null);
  var nextGroup = 1;
  var i = 0;
  while (i < groups.length) {
    final group = groups[i];
    if (group == null) {
      i++;
      continue;
    }
    var end = i + 1;
    while (end < groups.length && groups[end] == group) {
      end++;
    }
    if (end - i >= 2) {
      for (var j = i; j < end; j++) {
        result[j] = nextGroup;
      }
      nextGroup++;
    }
    i = end;
  }
  return result;
}

String _memberLetter(int memberIndex) {
  var n = memberIndex;
  final chars = <String>[];
  do {
    chars.add(String.fromCharCode(65 + (n % 26)));
    n = (n ~/ 26) - 1;
  } while (n >= 0);
  return chars.reversed.join();
}

/// Returns display labels for [groups] after normalizing.
///
/// Example: `[1, 1, null, 2, 2, 2]` -> `['A1', 'B1', null, 'A2', 'B2', 'C2']`.
List<String?> supersetLabels(List<int?> groups) {
  final normalized = normalizeSupersetGroups(groups);
  final labels = List<String?>.filled(normalized.length, null);
  var i = 0;
  while (i < normalized.length) {
    final group = normalized[i];
    if (group == null) {
      i++;
      continue;
    }
    var end = i + 1;
    while (end < normalized.length && normalized[end] == group) {
      end++;
    }
    for (var j = i; j < end; j++) {
      labels[j] = '${_memberLetter(j - i)}$group';
    }
    i = end;
  }
  return labels;
}

/// Labels for a finished workout, where only the group numbers say what was
/// done together: exercises sharing a number need not be neighbours. A number
/// on one exercise only is not a superset.
///
/// Example: `[2, null, 1, 2, 1]` -> `['A1', null, 'A2', 'B1', 'B2']`.
List<String?> supersetLabelsByAppearance(List<int?> groups) {
  // Map keys keep the order the groups first appear in.
  final members = <int, List<int>>{};
  for (var i = 0; i < groups.length; i++) {
    final group = groups[i];
    if (group != null) members.putIfAbsent(group, () => []).add(i);
  }

  final labels = List<String?>.filled(groups.length, null);
  var superset = 0;
  for (final indices in members.values) {
    if (indices.length < 2) continue;
    superset++;
    for (var i = 0; i < indices.length; i++) {
      labels[indices[i]] = '${_memberLetter(i)}$superset';
    }
  }
  return labels;
}

/// Returns the indices belonging to the superset at [index], or an empty list
/// if [index] is out of range or not part of a superset.
List<int> supersetMemberIndices(List<int?> groups, int index) {
  final normalized = normalizeSupersetGroups(groups);
  if (index < 0 || index >= normalized.length) return const [];
  final group = normalized[index];
  if (group == null) return const [];
  return [
    for (var i = 0; i < normalized.length; i++)
      if (normalized[i] == group) i,
  ];
}

int _nextFreshGroup(List<int?> normalized) {
  var maxGroup = 0;
  for (final g in normalized) {
    if (g != null && g > maxGroup) maxGroup = g;
  }
  return maxGroup + 1;
}

/// Links the gap between [index] and `[index] + 1`.
///
/// Both neighbouring runs (or single cards) around the gap become one
/// normalized superset.
List<int?> linkSupersetGap(List<int?> groups, int index) {
  final normalized = normalizeSupersetGroups(groups);
  if (index < 0 || index >= normalized.length - 1) return normalized;

  final leftGroup = normalized[index];
  final rightGroup = normalized[index + 1];
  if (leftGroup != null && leftGroup == rightGroup) return normalized;

  final merged = _nextFreshGroup(normalized);
  final next = List<int?>.from(normalized);

  if (leftGroup != null) {
    for (var i = 0; i < next.length; i++) {
      if (next[i] == leftGroup) next[i] = merged;
    }
  } else {
    next[index] = merged;
  }

  if (rightGroup != null) {
    for (var i = 0; i < next.length; i++) {
      if (next[i] == rightGroup) next[i] = merged;
    }
  } else {
    next[index + 1] = merged;
  }

  return normalizeSupersetGroups(next);
}

/// Unlinks the gap between [index] and `[index] + 1`.
///
/// Splits the superset at the gap; a side left with one exercise becomes
/// `null`, while a side with two or more stays a superset.
List<int?> unlinkSupersetGap(List<int?> groups, int index) {
  final normalized = normalizeSupersetGroups(groups);
  if (index < 0 || index >= normalized.length - 1) return normalized;

  final group = normalized[index];
  if (group == null || normalized[index + 1] != group) return normalized;

  final splitGroup = _nextFreshGroup(normalized);
  final next = List<int?>.from(normalized);
  for (var i = index + 1; i < next.length && next[i] == group; i++) {
    next[i] = splitGroup;
  }

  return normalizeSupersetGroups(next);
}
