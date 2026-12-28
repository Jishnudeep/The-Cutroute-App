import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/features/routines/superset_logic.dart';

void main() {
  group('normalizeSupersetGroups', () {
    test('returns empty list for empty input', () {
      expect(normalizeSupersetGroups([]), []);
    });

    test(
      'turns isolated single numbers into null and renumbers runs 1, 2, ...',
      () {
        expect(normalizeSupersetGroups([7, 7, null, 7, 3, 3, 3]), [
          1,
          1,
          null,
          null,
          2,
          2,
          2,
        ]);
      },
    );

    test('splits non-neighbouring equal numbers into separate supersets', () {
      expect(normalizeSupersetGroups([4, 4, null, 4, 4]), [1, 1, null, 2, 2]);
    });

    test('drops all singles even when separated by other groups', () {
      expect(normalizeSupersetGroups([1]), [null]);
      expect(normalizeSupersetGroups([1, 2, 1]), [null, null, null]);
      expect(normalizeSupersetGroups([null, null]), [null, null]);
    });

    test('keeps adjacent distinct supersets distinct and renumbered', () {
      expect(normalizeSupersetGroups([9, 9, 5, 5, 5]), [1, 1, 2, 2, 2]);
    });

    test('does not mutate input list', () {
      final input = [7, 7, 3];
      final output = normalizeSupersetGroups(input);
      expect(input, [7, 7, 3]);
      expect(output, [1, 1, null]);
    });
  });

  group('supersetLabels', () {
    test('assigns A1, B1, A2, B2, C2 for valid runs and null for singles', () {
      expect(supersetLabels([1, 1, null, 2, 2, 2]), [
        'A1',
        'B1',
        null,
        'A2',
        'B2',
        'C2',
      ]);
    });

    test('normalizes before assigning labels', () {
      expect(supersetLabels([5, 5, 9, 5, 5]), ['A1', 'B1', null, 'A2', 'B2']);
    });

    test('does not crash past 26 members in one superset', () {
      final groups = List<int?>.filled(28, 1);
      final labels = supersetLabels(groups);
      expect(labels, hasLength(28));
      expect(labels[0], 'A1');
      expect(labels[25], 'Z1');
      expect(labels[26], 'AA1');
      expect(labels[27], 'AB1');
    });
  });

  group('supersetMemberIndices', () {
    test('returns all member indices for a superset member', () {
      final groups = [1, 1, null, 2, 2, 2];
      expect(supersetMemberIndices(groups, 0), [0, 1]);
      expect(supersetMemberIndices(groups, 1), [0, 1]);
      expect(supersetMemberIndices(groups, 2), isEmpty);
      expect(supersetMemberIndices(groups, 4), [3, 4, 5]);
    });

    test('handles out-of-range and unnormalized inputs', () {
      expect(supersetMemberIndices([5, null, 5], 0), isEmpty);
      expect(supersetMemberIndices([5, 5], -1), isEmpty);
      expect(supersetMemberIndices([5, 5], 2), isEmpty);
    });
  });

  group('linkSupersetGap', () {
    test('links two unlinked neighbours into a superset', () {
      expect(linkSupersetGap([null, null], 0), [1, 1]);
      expect(linkSupersetGap([null, null, null], 1), [null, 1, 1]);
    });

    test('extends an existing superset to a neighbour', () {
      expect(linkSupersetGap([1, 1, null], 1), [1, 1, 1]);
      expect(linkSupersetGap([null, 1, 1], 0), [1, 1, 1]);
    });

    test('merges two neighbouring supersets into one', () {
      expect(linkSupersetGap([1, 1, 2, 2], 1), [1, 1, 1, 1]);
      expect(linkSupersetGap([1, 1, 2, 2, null, 3, 3], 1), [
        1,
        1,
        1,
        1,
        null,
        2,
        2,
      ]);
    });

    test('ignores out-of-range gap index while normalizing', () {
      expect(linkSupersetGap([7, 7, 3], -1), [1, 1, null]);
      expect(linkSupersetGap([7, 7, 3], 2), [1, 1, null]);
    });
  });

  group('unlinkSupersetGap', () {
    test('unlinking a pair clears both members', () {
      expect(unlinkSupersetGap([1, 1], 0), [null, null]);
    });

    test('unlinking inside a triple leaves the remaining pair linked', () {
      expect(unlinkSupersetGap([1, 1, 1], 0), [null, 1, 1]);
      expect(unlinkSupersetGap([1, 1, 1], 1), [1, 1, null]);
    });

    test('unlinking the middle of four creates two supersets of two', () {
      expect(unlinkSupersetGap([1, 1, 1, 1], 1), [1, 1, 2, 2]);
    });

    test('unlinking the edge of four leaves a triple and a single', () {
      expect(unlinkSupersetGap([1, 1, 1, 1], 0), [null, 1, 1, 1]);
      expect(unlinkSupersetGap([1, 1, 1, 1], 2), [1, 1, 1, null]);
    });

    test('unlinking an already-unlinked gap is a no-op (normalized)', () {
      expect(unlinkSupersetGap([1, 1, 2, 2], 1), [1, 1, 2, 2]);
      expect(unlinkSupersetGap([5, null, 5], 0), [null, null, null]);
    });
  });
}
