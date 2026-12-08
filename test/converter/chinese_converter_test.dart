import 'package:bili_novel_packer/converter/chinese_converter.dart';
import 'package:test/test.dart';

void main() {
  group('s2t', () {
    test('prefers a phrase match over individual characters', () {
      expect(s2t('头发 发 发财'), '頭髮 發 發財');
    });

    test('maps the same simplified character differently by context', () {
      expect(s2t('干杯、干活、干燥'), '乾杯、幹活、乾燥');
    });

    test('keeps an identity phrase before converting the following phrase', () {
      expect(s2t('皇后后来'), '皇后後來');
    });

    test('converts neighboring phrases without separators', () {
      expect(s2t('头发理发'), '頭髮理髮');
    });

    test('converts Chinese in multiline text with Latin labels and digits', () {
      expect(s2t('A1: 开发\r\nB2: 后台！'), 'A1: 開發\r\nB2: 後臺！');
    });

    test('converts supplementary characters and preserves unmatched text', () {
      expect(s2t('𪠟 😀abc!\n'), '㓄 😀abc!\n');
    });

    test('returns an empty string for empty input', () {
      expect(s2t(''), isEmpty);
    });
  });

  group('t2s', () {
    test('prefers a phrase match over individual characters', () {
      expect(t2s('瞭解 瞭 0多隻'), '了解 瞭 0多只');
    });

    test('maps different traditional terms to the same simplified term', () {
      expect(t2s('軟體、軟件、體'), '软件、软件、体');
    });

    test(
      'preserves a name while simplifying the same character in a phrase',
      () {
        expect(t2s('乾隆、乾燥、乾杯'), '乾隆、干燥、干杯');
      },
    );

    test('converts neighboring phrases without separators', () {
      expect(t2s('頭髮理髮'), '头发理发');
    });

    test('converts Chinese in multiline text with Latin labels and digits', () {
      expect(t2s('A1: 3隻\r\nB2: 麵條！'), 'A1: 3只\r\nB2: 面条！');
    });

    test('produces supplementary characters and preserves unmatched text', () {
      expect(t2s('㓄 😀abc!\n'), '𪠟 😀abc!\n');
    });

    test('returns an empty string for empty input', () {
      expect(t2s(''), isEmpty);
    });
  });

  group('zhconvert.org comment samples', () {
    // Samples from https://zhconvert.org/. Expected values follow our dictionaries.
    const cases = [
      ('咖哩', '咖哩', '咖哩'),
      ('憑藉', '凭借', '憑藉'),
      ('太后知后觉', '太后知后觉', '太后知後覺'),
      ('紬', '䌷', '紬'),
      ('䌷', '䌷', '紬'),
      ('追根究底', '追根究底', '追根究底'),
    ];

    for (final (input, simplified, traditional) in cases) {
      test('simplifies $input to $simplified', () {
        expect(t2s(input), simplified);
      });

      test('traditionalizes $input to $traditional', () {
        expect(s2t(input), traditional);
      });
    }
  });
}
