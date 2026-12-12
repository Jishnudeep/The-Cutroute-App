import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/core/utils/pluralize.dart';

void main() {
  group('pluralize', () {
    test('one is singular', () => expect(pluralize(1, 'set'), '1 set'));
    test('zero is plural', () => expect(pluralize(0, 'set'), '0 sets'));
    test('many is plural', () => expect(pluralize(12, 'set'), '12 sets'));
    test(
      'custom plural',
      () => expect(pluralize(2, 'person', plural: 'people'), '2 people'),
    );
    test(
      'custom plural is not used for one',
      () => expect(pluralize(1, 'person', plural: 'people'), '1 person'),
    );
  });
}
