import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:cutroute/core/utils/code_point_limit_formatter.dart';
import 'package:cutroute/features/nutrition/meal_estimate_sources.dart';
import 'package:cutroute/features/nutrition/nutrition_logic.dart';
import 'package:cutroute/features/nutrition/nutrition_models.dart';
import 'package:cutroute/features/nutrition/photo_consent_store.dart';

class _MockFlutterSecureStorage extends Mock implements FlutterSecureStorage {}

void main() {
  group('MealEstimate sources and search_suggestions_html parsing', () {
    test('old response without new fields parses with empty defaults', () {
      final estimate = MealEstimate.fromJson({
        'dishes': [
          {
            'name': 'Oats',
            'calories': 200,
            'protein_g': 8.0,
            'carbs_g': 34.0,
            'fat_g': 4.0,
          },
        ],
        'total': {
          'calories': 200,
          'protein_g': 8.0,
          'carbs_g': 34.0,
          'fat_g': 4.0,
        },
        'confidence': 'medium',
        'source': 'text',
      });
      expect(estimate.sources, isEmpty);
      expect(estimate.searchSuggestionsHtml, isNull);
    });

    test('parses valid sources and keeps suggestions HTML unmodified', () {
      const html = '  <div class="chips">Google&nbsp;Search</div>\n';
      final estimate = MealEstimate.fromJson({
        'dishes': const [],
        'total': {
          'calories': 0,
          'protein_g': 0.0,
          'carbs_g': 0.0,
          'fat_g': 0.0,
        },
        'confidence': 'low',
        'source': 'photo',
        'sources': [
          {'title': 'First', 'url': 'https://example.com/1'},
          {'title': '', 'url': 'https://example.com/2'},
          'not-a-map',
          {'title': 'Missing URL'},
          {'title': 123, 'url': 456},
        ],
        'search_suggestions_html': html,
      });

      expect(estimate.sources, hasLength(2));
      expect(estimate.sources[0].title, 'First');
      expect(estimate.sources[0].url, 'https://example.com/1');
      expect(estimate.sources[1].title, 'https://example.com/2');
      expect(estimate.sources[1].url, 'https://example.com/2');
      expect(estimate.searchSuggestionsHtml, html);
    });

    test('tolerates wrong shapes for sources and search_suggestions_html', () {
      final estimate = MealEstimate.fromJson({
        'dishes': const [],
        'total': {
          'calories': 0,
          'protein_g': 0.0,
          'carbs_g': 0.0,
          'fat_g': 0.0,
        },
        'confidence': 'high',
        'source': 'text',
        'sources': {'unexpected': 'object'},
        'search_suggestions_html': 42,
      });
      expect(estimate.sources, isEmpty);
      expect(estimate.searchSuggestionsHtml, isNull);

      final blankHtml = MealEstimate.fromJson({
        'dishes': const [],
        'total': {
          'calories': 0,
          'protein_g': 0.0,
          'carbs_g': 0.0,
          'fat_g': 0.0,
        },
        'confidence': 'high',
        'source': 'text',
        'search_suggestions_html': '   ',
      });
      expect(blankHtml.searchSuggestionsHtml, isNull);
    });
  });

  group('decideSuggestionsNavigation', () {
    test('allows about:blank and data: only for main frame', () {
      expect(
        decideSuggestionsNavigation('about:blank'),
        SuggestionsNavigationAction.allowLocal,
      );
      expect(
        decideSuggestionsNavigation('about:blank', isMainFrame: false),
        SuggestionsNavigationAction.prevent,
      );
      expect(
        decideSuggestionsNavigation('data:text/html;charset=utf-8,hello'),
        SuggestionsNavigationAction.allowLocal,
      );
      expect(
        decideSuggestionsNavigation(
          'data:text/html;charset=utf-8,hello',
          isMainFrame: false,
        ),
        SuggestionsNavigationAction.prevent,
      );
    });

    test('opens https URLs with a host externally', () {
      expect(
        decideSuggestionsNavigation('https://www.google.com/search?q=chicken'),
        SuggestionsNavigationAction.openExternal,
      );
      expect(
        decideSuggestionsNavigation('HTTPS://example.com/path'),
        SuggestionsNavigationAction.openExternal,
      );
      expect(
        decideSuggestionsNavigation('https://'),
        SuggestionsNavigationAction.prevent,
      );
    });

    test('prevents all other schemes and invalid URLs', () {
      for (final blocked in [
        'http://example.com',
        'javascript:alert(1)',
        'file:///etc/passwd',
        'mailto:test@example.com',
        'tel:12345',
        'intent://scan',
        'about:srcdoc',
        '',
        'not a url',
      ]) {
        expect(
          decideSuggestionsNavigation(blocked),
          SuggestionsNavigationAction.prevent,
          reason: 'Expected $blocked to be prevented',
        );
      }
    });
  });

  group('parseHttpsUri and platform support', () {
    test('parseHttpsUri accepts only https URLs with a host', () {
      expect(
        parseHttpsUri('https://example.com/a?b=1'),
        Uri.parse('https://example.com/a?b=1'),
      );
      expect(parseHttpsUri('http://example.com'), isNull);
      expect(parseHttpsUri('javascript:alert(1)'), isNull);
      expect(parseHttpsUri('https://'), isNull);
      expect(parseHttpsUri(''), isNull);
    });

    test(
      'isSearchSuggestionsPlatformSupported matches Android and iOS only',
      () {
        expect(
          isSearchSuggestionsPlatformSupported(
            TargetPlatform.android,
            isWeb: false,
          ),
          isTrue,
        );
        expect(
          isSearchSuggestionsPlatformSupported(
            TargetPlatform.iOS,
            isWeb: false,
          ),
          isTrue,
        );
        expect(
          isSearchSuggestionsPlatformSupported(
            TargetPlatform.android,
            isWeb: true,
          ),
          isFalse,
        );
        for (final p in [
          TargetPlatform.windows,
          TargetPlatform.macOS,
          TargetPlatform.linux,
          TargetPlatform.fuchsia,
        ]) {
          expect(
            isSearchSuggestionsPlatformSupported(p, isWeb: false),
            isFalse,
            reason: 'Expected $p to be unsupported',
          );
        }
      },
    );
  });

  group('Unicode code point truncation and formatter', () {
    test('truncateCodePoints counts runes and preserves surrogate pairs', () {
      expect(truncateCodePoints('hello', 10), 'hello');
      expect(truncateCodePoints('hello', 3), 'hel');
      expect(truncateCodePoints('🍛🍜🍣', 2), '🍛🍜');
      expect(truncateCodePoints('abc', 0), '');
    });

    test('CodePointLimitingTextInputFormatter enforces 300 code points', () {
      const formatter = CodePointLimitingTextInputFormatter(300);
      final emoji301 = '🍛' * 301;
      final formatted = formatter.formatEditUpdate(
        TextEditingValue.empty,
        TextEditingValue(
          text: emoji301,
          selection: TextSelection.collapsed(offset: emoji301.length),
        ),
      );
      expect(formatted.text.runes.length, 300);

      // Typing at limit in the middle keeps oldValue instead of dropping the end.
      final full = 'a' * 300;
      final inserted = '${'a' * 10}x${'a' * 290}';
      final rejected = formatter.formatEditUpdate(
        TextEditingValue(
          text: full,
          selection: const TextSelection.collapsed(offset: 10),
        ),
        TextEditingValue(
          text: inserted,
          selection: const TextSelection.collapsed(offset: 11),
        ),
      );
      expect(rejected.text, full);
    });
  });

  group('SecurePhotoConsentStore v2 key', () {
    test('reads, writes, and clears the _v2 storage key', () async {
      final storage = _MockFlutterSecureStorage();
      const expectedKey = 'nutrition_photo_gemini_notice_accepted_v2';
      when(
        () => storage.read(key: expectedKey),
      ).thenAnswer((_) async => 'true');
      when(
        () => storage.write(key: expectedKey, value: 'true'),
      ).thenAnswer((_) async {});
      when(() => storage.delete(key: expectedKey)).thenAnswer((_) async {});

      final store = SecurePhotoConsentStore(storage: storage);
      expect(await store.hasAccepted(), isTrue);
      await store.markAccepted();
      await store.clear();

      verify(() => storage.read(key: expectedKey)).called(1);
      verify(() => storage.write(key: expectedKey, value: 'true')).called(1);
      verify(() => storage.delete(key: expectedKey)).called(1);
    });
  });
}
