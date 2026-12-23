import 'dart:io';

import 'package:bili_novel_packer/light_novel/bili_novel/bili_novel_captcha_recognizer.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

void main() {
  final recognizer = BiliNovelCaptchaRecognizer();

  test('recognizes representative glyph shapes', () {
    const expected = {
      '0657.png': '0657',
      '5500.png': '5500',
      '5482.png': '5482',
      '1101.png': '1101',
      '3121.png': '3121',
    };

    for (final entry in expected.entries) {
      final result = recognizer.recognizeFile(
        'tools/bilinovel-checkcodes/${entry.key}',
      );
      expect(result.isComplete, isTrue, reason: entry.key);
      expect(result.code, entry.value, reason: entry.key);
      expect(result.confidence, 1.0, reason: entry.key);
      expect(result.glyphs, hasLength(BiliNovelCaptchaRecognizer.digitCount));
    }
  });

  test('recognizes every image in the sample directory', () {
    final files = Directory('tools/bilinovel-checkcodes')
        .listSync()
        .whereType<File>()
        .where((file) => file.path.toLowerCase().endsWith('.png'))
        .toList();

    expect(files, hasLength(100));
    for (final file in files) {
      final result = recognizer.recognizeFile(file.path);
      expect(result.isComplete, isTrue, reason: file.path);
      expect(result.code, matches(RegExp(r'^\d{4}$')), reason: file.path);
      expect(result.confidence, 1.0, reason: file.path);
      expect(
        path.basenameWithoutExtension(file.path),
        result.code,
        reason: file.path,
      );
    }
  });
}
