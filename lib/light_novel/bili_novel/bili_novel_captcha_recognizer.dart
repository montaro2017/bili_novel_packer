import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as image;

/// A solid-color glyph layer that matched one of the digit templates.
class CaptchaGlyphMatch {
  const CaptchaGlyphMatch({
    required this.digit,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.pixelCount,
    required this.score,
  });

  final String digit;
  final int left;
  final int top;
  final int width;
  final int height;
  final int pixelCount;

  /// Dice similarity between the isolated layer and the glyph template.
  final double score;
}

/// Result of recognizing one BiliNovel captcha image.
class CaptchaRecognition {
  const CaptchaRecognition(this.glyphs);

  final List<CaptchaGlyphMatch> glyphs;

  String get code => glyphs.map((glyph) => glyph.digit).join();

  bool get isComplete => glyphs.length == BiliNovelCaptchaRecognizer.digitCount;

  double get confidence {
    if (glyphs.isEmpty) return 0;
    return glyphs
        .map((glyph) => glyph.score)
        .reduce((left, right) => math.min(left, right));
  }
}

/// Template-matching recognizer for BiliNovel's 61x22 RGB captcha.
///
/// The captcha uses a fixed bitmap font. Every digit has a solid-color main
/// layer and a shifted shadow layer of another color; random solid-color
/// polylines act as noise. The recognizer groups foreground pixels by color,
/// crops every candidate layer and compares its bitmap with the ten digit
/// templates. The shadow and noise layers are rejected because they do not
/// resemble a complete glyph closely enough.
class BiliNovelCaptchaRecognizer {
  BiliNovelCaptchaRecognizer();

  static const int digitCount = 4;
  static const double minimumMatchScore = 0.95;

  static final List<_GlyphTemplate> _templates = _glyphRows.entries
      .map(
        (entry) => _GlyphTemplate.fromRows(entry.key, entry.value),
      )
      .toList(growable: false);

  static const Map<String, List<String>> _glyphRows = {
    '0': [
      '...##...',
      '..####..',
      '.##..##.',
      '##....##',
      '##....##',
      '##....##',
      '##....##',
      '.##..##.',
      '..####..',
      '...##...',
    ],
    '1': [
      '..##....',
      '.###....',
      '####....',
      '..##....',
      '..##....',
      '..##....',
      '..##....',
      '..##....',
      '..##....',
      '######..',
    ],
    '2': [
      '..####..',
      '.##..##.',
      '##....##',
      '......##',
      '.....##.',
      '....##..',
      '...##...',
      '..##....',
      '.##.....',
      '########',
    ],
    '3': [
      '.#####..',
      '##...##.',
      '......##',
      '.....##.',
      '...###..',
      '.....##.',
      '......##',
      '......##',
      '##...##.',
      '.#####..',
    ],
    '4': [
      '.....##.',
      '....###.',
      '...####.',
      '..##.##.',
      '.##..##.',
      '##...##.',
      '########',
      '.....##.',
      '.....##.',
      '.....##.',
    ],
    '5': [
      '#######.',
      '##......',
      '##......',
      '##.###..',
      '###..##.',
      '......##',
      '......##',
      '##....##',
      '.##..##.',
      '..####..',
    ],
    '6': [
      '..####..',
      '.##..##.',
      '##....#.',
      '##......',
      '##.###..',
      '###..##.',
      '##....##',
      '##....##',
      '.##..##.',
      '..####..',
    ],
    '7': [
      '########',
      '......##',
      '......##',
      '.....##.',
      '....##..',
      '...##...',
      '..##....',
      '.##.....',
      '##......',
      '##......',
    ],
    '8': [
      '..####..',
      '.##..##.',
      '##....##',
      '.##..##.',
      '..####..',
      '.##..##.',
      '##....##',
      '##....##',
      '.##..##.',
      '..####..',
    ],
    '9': [
      '..####..',
      '.##..##.',
      '##....##',
      '##....##',
      '.##..###',
      '..###.##',
      '......##',
      '.#....##',
      '.##..##.',
      '..####..',
    ],
  };

  CaptchaRecognition recognizeFile(String path) {
    return recognizePng(File(path).readAsBytesSync());
  }

  CaptchaRecognition recognizePng(Uint8List bytes) {
    final decoded = image.decodePng(bytes);
    if (decoded == null) {
      throw const FormatException('Unable to decode the PNG captcha.');
    }
    return recognizeImage(decoded);
  }

  CaptchaRecognition recognizeImage(image.Image source) {
    final width = source.width;
    final height = source.height;
    final pixels = Uint32List(width * height);

    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final pixel = source.getPixel(x, y);
        pixels[y * width + x] =
            (pixel.r.toInt() << 16) | (pixel.g.toInt() << 8) | pixel.b.toInt();
      }
    }

    final layers = <int, _ColorLayer>{};
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final color = pixels[y * width + x];
        layers.putIfAbsent(color, () => _ColorLayer(color)).add(x, y);
      }
    }

    final matches = <CaptchaGlyphMatch>[];
    for (final layer in layers.values) {
      // Background colors are vertical-gradient columns: a single-pixel-wide
      // color that spans almost the full image height.
      if (layer.width == 1 && layer.height >= height - 2) continue;

      _TemplateMatch? bestMatch;
      for (final template in _templates) {
        if (template.width != layer.width || template.height != layer.height) {
          continue;
        }

        final score = template.similarity(layer, pixels, width);
        if (bestMatch == null || score > bestMatch.score) {
          bestMatch = _TemplateMatch(template, score);
        }
      }

      if (bestMatch == null || bestMatch.score < minimumMatchScore) continue;

      matches.add(
        CaptchaGlyphMatch(
          digit: bestMatch.template.digit,
          left: layer.minX,
          top: layer.minY,
          width: layer.width,
          height: layer.height,
          pixelCount: layer.pixelCount,
          score: bestMatch.score,
        ),
      );
    }

    matches.sort((left, right) {
      final byX = left.left.compareTo(right.left);
      return byX != 0 ? byX : left.top.compareTo(right.top);
    });
    return CaptchaRecognition(List.unmodifiable(matches));
  }
}

class _GlyphTemplate {
  _GlyphTemplate({
    required this.digit,
    required this.width,
    required this.height,
    required this.cells,
    required this.pixelCount,
  });

  factory _GlyphTemplate.fromRows(String digit, List<String> rows) {
    final minX = rows
        .map((row) => row.indexOf('#'))
        .reduce((left, right) => math.min(left, right));
    final maxX = rows
        .map((row) => row.lastIndexOf('#'))
        .reduce((left, right) => math.max(left, right));
    final minY = rows.indexWhere((row) => row.contains('#'));
    final maxY = rows.lastIndexWhere((row) => row.contains('#'));

    final cells = <bool>[];
    for (var y = minY; y <= maxY; y++) {
      for (var x = minX; x <= maxX; x++) {
        cells.add(rows[y][x] == '#');
      }
    }

    return _GlyphTemplate(
      digit: digit,
      width: maxX - minX + 1,
      height: maxY - minY + 1,
      cells: List.unmodifiable(cells),
      pixelCount: cells.where((cell) => cell).length,
    );
  }

  final String digit;
  final int width;
  final int height;
  final List<bool> cells;
  final int pixelCount;

  double similarity(_ColorLayer layer, Uint32List pixels, int imageWidth) {
    var intersection = 0;
    var index = 0;
    for (var y = layer.minY; y <= layer.maxY; y++) {
      for (var x = layer.minX; x <= layer.maxX; x++) {
        if (cells[index] && pixels[y * imageWidth + x] == layer.color) {
          intersection++;
        }
        index++;
      }
    }
    return (2 * intersection) / (layer.pixelCount + pixelCount);
  }
}

class _ColorLayer {
  _ColorLayer(this.color);

  final int color;
  int minX = 1 << 30;
  int minY = 1 << 30;
  int maxX = -1;
  int maxY = -1;
  int pixelCount = 0;

  int get width => maxX - minX + 1;
  int get height => maxY - minY + 1;

  void add(int x, int y) {
    if (x < minX) minX = x;
    if (x > maxX) maxX = x;
    if (y < minY) minY = y;
    if (y > maxY) maxY = y;
    pixelCount++;
  }
}

class _TemplateMatch {
  const _TemplateMatch(this.template, this.score);

  final _GlyphTemplate template;
  final double score;
}
