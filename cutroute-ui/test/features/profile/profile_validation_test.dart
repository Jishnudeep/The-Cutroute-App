import 'package:flutter_test/flutter_test.dart';
import 'package:cutroute/features/profile/profile_validation.dart';

void main() {
  group('limits match backend/schemas/common.py', () {
    test('age 18 to 100', () {
      expect(validateAge('17'), 'Enter an age between 18 and 100');
      expect(validateAge('18'), isNull);
      expect(validateAge('100'), isNull);
      expect(validateAge('101'), 'Enter an age between 18 and 100');
    });

    test('age must be a whole number', () {
      expect(validateAge('25.5'), isNotNull);
      expect(validateAge('abc'), isNotNull);
    });

    test('height 120 to 230 cm', () {
      expect(
        validateHeightCm('119.9'),
        'Enter a height between 120 and 230 cm',
      );
      expect(validateHeightCm('120'), isNull);
      expect(validateHeightCm('230'), isNull);
      expect(validateHeightCm('231'), isNotNull);
    });

    test('weight 35 to 300 kg, and target weight says so', () {
      expect(validateWeightKg('34'), 'Enter a weight between 35 and 300 kg');
      expect(validateWeightKg('35'), isNull);
      expect(validateWeightKg('300'), isNull);
      expect(validateWeightKg('300.1'), isNotNull);
      expect(
        validateWeightKg('20', noun: 'target weight'),
        'Enter a target weight between 35 and 300 kg',
      );
    });

    test('empty is fine because every field is optional', () {
      expect(validateAge(''), isNull);
      expect(validateAge(null), isNull);
      expect(validateHeightCm('  '), isNull);
      expect(validateWeightKg(''), isNull);
    });

    test('a comma works as the decimal mark; NaN and infinity are refused', () {
      expect(parseDecimal('72,5'), 72.5);
      expect(validateWeightKg('72,5'), isNull);
      for (final bad in const ['NaN', 'Infinity', '-Infinity', '1e999']) {
        expect(parseDecimal(bad), isNull);
        expect(validateHeightCm(bad), 'Enter a height between 120 and 230 cm');
        expect(validateWeightKg(bad), 'Enter a weight between 35 and 300 kg');
        expect(
          validateWeightKg(bad, noun: 'target weight'),
          'Enter a target weight between 35 and 300 kg',
        );
      }
    });
  });
}
