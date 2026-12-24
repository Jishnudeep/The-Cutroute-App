import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _oldImportPattern = RegExp(
  r"""import\s+['"][^'"]*(?:theme/colors\.dart|theme/typography\.dart)['"]|import\s+['"](?:colors\.dart|typography\.dart)['"]""",
);
final _manropePattern = RegExp(r'manrope', caseSensitive: false);
final _colorLiteralPattern = RegExp(
  r'\bColor\s*\(\s*0x|\bColor\.fromARGB\b|\bColor\.fromRGBO\b',
);
final _disallowedColorsMemberPattern = RegExp(
  r'\bColors\.(?!transparent\b|black\b)[A-Za-z_][A-Za-z0-9_]*',
);

const _colorLiteralAllowedFile = 'lib/core/theme/orange_theme.dart';

List<String> _findViolationsInFile(String relPath, String contents) {
  final normalized = relPath.replaceAll(r'\', '/');
  final violations = <String>[];
  final lines = contents.split(RegExp(r'\r?\n'));

  for (var i = 0; i < lines.length; i++) {
    final line = lines[i];
    final lineNumber = i + 1;

    if (_oldImportPattern.hasMatch(line)) {
      violations.add('$normalized:$lineNumber: imports deleted old theme file');
    }
    if (_manropePattern.hasMatch(line)) {
      violations.add('$normalized:$lineNumber: mentions Manrope');
    }
    if (normalized != _colorLiteralAllowedFile &&
        _colorLiteralPattern.hasMatch(line)) {
      violations.add(
        '$normalized:$lineNumber: builds a Color literal outside orange_theme.dart',
      );
    }
    if (_disallowedColorsMemberPattern.hasMatch(line)) {
      violations.add(
        '$normalized:$lineNumber: uses disallowed Colors.* member',
      );
    }
  }

  return violations;
}

void main() {
  test('lib/ has no old theme imports, Manrope, or raw colors', () {
    final libDir = Directory('lib');
    expect(
      libDir.existsSync(),
      isTrue,
      reason: 'Expected cutroute-ui/lib directory from working directory',
    );

    final dartFiles =
        libDir
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .toList()
          ..sort((a, b) => a.path.compareTo(b.path));

    expect(dartFiles, isNotEmpty);

    final violations = <String>[];
    for (final file in dartFiles) {
      final relPath = file.path.replaceAll(r'\', '/');
      violations.addAll(
        _findViolationsInFile(relPath, file.readAsStringSync()),
      );
    }

    expect(
      violations,
      isEmpty,
      reason: 'Found old-look guard violations:\n${violations.join('\n')}',
    );
  });
}
