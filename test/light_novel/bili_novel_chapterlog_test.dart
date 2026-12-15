import 'dart:io';

import 'package:bili_novel_packer/light_novel/bili_novel/bili_novel_chapterlog.dart';
import 'package:html/parser.dart';
import 'package:test/test.dart';

void main() {
  // Captured from the URL reported in the parse failure. Keep this offline so
  // changes to the website cannot silently change the regression test.
  final script = File(
    'test/light_novel/fixtures/chapterlog_ab_891eca5.js',
  ).readAsStringSync();

  test('parses the reported obfuscated script', () {
    final template = BiliChapterLogTemplate.tryParse(script);
    expect(template, isNotNull);
    expect(template!.fixedLength, 20);
    expect(template.seedMultiplier, 891);
    expect(template.seedOffset, 403);
    expect(template.a, 9302);
    expect(template.c, 49397);
    expect(template.mod, 233280);
  });

  test('resolves the versioned script URL and caches its template', () async {
    final urls = <String>[];
    final resolver = BiliChapterLogResolver(
      loadScript: (url) async {
        urls.add(url);
        return script;
      },
    );
    const src = '/themes/zhmb/js/chapterlog.js?v=ab-891eca5e62af3514b6852aeb';
    for (final chapterId in [12345, 67890]) {
      final params = await resolver.getShuffleParams(
        'https://www.bilinovel.net',
        parse(
          '<script>var ReadParams={chapterid:"$chapterId"};</script>'
          '<script src="$src"></script>',
        ),
      );
      expect(params, {
        'fixedLength': 20,
        'seed': chapterId * 891 + 403,
        'a': 9302,
        'c': 49397,
        'mod': 233280,
      });
    }
    expect(urls, ['https://www.bilinovel.net$src']);
  });

  test('finds the renamed history script on chapter 158365', () async {
    final urls = <String>[];
    final resolver = BiliChapterLogResolver(
      loadScript: (url) async {
        urls.add(url);
        return script;
      },
    );
    final params = await resolver.getShuffleParams(
      'https://bilinovel.net',
      parse('''
        <script>var ReadParams={chapterid:'158365'};</script>
        <script src="/themes/zhmb/js/readtools.js?few8a0"></script>
        <script src="https://www.bilinovel.net/scripts/json2.js"></script>
        <script src="/themes/zhmb/js/dthuqf6.js"></script>
        <script src="/themes/zhmb/js/other.js"></script>
      '''),
    );
    expect(urls, ['https://bilinovel.net/themes/zhmb/js/dthuqf6.js']);
    expect(params?['seed'], 158365 * 891 + 403);
  });

  test('still parses plain arithmetic expressions', () {
    final template = BiliChapterLogTemplate.tryParse('''
      if (historyIndex >= 0) { history.splice(historyIndex, 1); }
      var seed = Number(chapterId) * 23 + 403;
      if (length > (10 + 10)) {
        seed = (seed * 9301 + 49297) % 233280;
      }
    ''');
    expect(template?.toShuffleParams(123), {
      'fixedLength': 20,
      'seed': 3232,
      'a': 9301,
      'c': 49297,
      'mod': 233280,
    });
  });

  test('still parses arithmetic wrapped in obfuscated helper calls', () {
    final template = BiliChapterLogTemplate.tryParse('''
      var seed = ops.add(ops.multiply(Number(id), 23), 403), indices = [];
      seed = ops.mod(ops.add(ops.multiply(seed, 9301), 49297), 233280);
    ''');
    expect(template?.toShuffleParams(123), {
      'fixedLength': 20,
      'seed': 3232,
      'a': 9301,
      'c': 49297,
      'mod': 233280,
    });
  });

  test('does not assume the fixed prefix length is always 20', () {
    final template = BiliChapterLogTemplate.tryParse(r'''
      var $fixed = (7 + 5), $seed = Number($chapter) * 3 + 4, indices = [];
      if (length > $fixed) {
        $seed = ($seed * 9301 + 49297) % 233280;
      }
    ''');
    expect(template?.toShuffleParams(10), {
      'fixedLength': 12,
      'seed': 34,
      'a': 9301,
      'c': 49297,
      'mod': 233280,
    });
  });

  test('rejects an incomplete script', () {
    expect(
      BiliChapterLogTemplate.tryParse('var seed = Number(id) * 23;'),
      isNull,
    );
  });
}
