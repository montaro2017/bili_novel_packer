import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:bili_novel_packer/light_novel/bili_novel/bili_novel_captcha_templates.dart';
import 'package:image/image.dart' as image;

/// A solid-color glyph layer that matched one of the character templates.
class CaptchaGlyphMatch {
  const CaptchaGlyphMatch({
    required this.character,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.pixelCount,
    required this.score,
  });

  /// The recognized lowercase letter or digit.
  final String character;

  /// Kept for callers written before the captcha contained letters.
  @Deprecated('Use character instead.')
  String get digit => character;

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

  String get code => glyphs.map((glyph) => glyph.character).join();

  bool get isComplete =>
      glyphs.length == BiliNovelCaptchaRecognizer.characterCount;

  double get confidence {
    if (!isComplete) return 0;
    return glyphs
        .map((glyph) => glyph.score)
        .reduce((left, right) => math.min(left, right));
  }
}

/// Template-matching recognizer for BiliNovel's 61x22 RGB captcha.
///
/// The captcha contains four lowercase ASCII letters or digits drawn in a
/// fixed bitmap font. Each character has a primary solid-color layer and a
/// smaller, slightly shifted shadow layer. Random solid-color dots and
/// polylines add noise, while the background is a smooth gradient whose color
/// only varies by column.
///
/// The recognizer estimates that background, groups foreground pixels by
/// exact color, rejects the noise, and separates each glyph's primary layer
/// from its shadow. Primary layers are clean copies of the fixed font, so
/// matching them against the 36 canonical bitmaps is both simpler and much
/// more reliable than trying to classify the heavily overlaid whole shapes.
class BiliNovelCaptchaRecognizer {
  BiliNovelCaptchaRecognizer();

  static const int characterCount = 4;

  /// Kept as a compatibility alias; captcha characters are no longer digits.
  @Deprecated('Use characterCount instead.')
  static const int digitCount = characterCount;

  /// Minimum Dice similarity accepted by the tolerant fallback matcher.
  static const double minimumMatchScore = 0.72;

  static final List<_GlyphTemplate> _templates = biliNovelCaptchaGlyphRows
      .entries
      .map((entry) => _GlyphTemplate.fromRows(entry.key, entry.value))
      .toList(growable: false);

  static final Map<String, _GlyphTemplate> _templatesByBitmap = {
    for (final template in _templates) template.bitmapKey: template,
  };

  CaptchaRecognition recognizeFile(String path) {
    return recognizePng(File(path).readAsBytesSync());
  }

  CaptchaRecognition recognizePng(Uint8List bytes) {
    image.Image? decoded;
    try {
      decoded = image.decodePng(bytes);
    } on image.ImageException catch (error) {
      throw FormatException('Unable to decode the PNG captcha.', error);
    }
    if (decoded == null) {
      throw const FormatException('Unable to decode the PNG captcha.');
    }
    return recognizeImage(decoded);
  }

  CaptchaRecognition recognizeImage(image.Image source) {
    final width = source.width;
    final height = source.height;
    if (width == 0 || height == 0) {
      return const CaptchaRecognition([]);
    }

    final pixels = Uint32List(width * height);
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final pixel = source.getPixel(x, y);
        pixels[y * width + x] =
            (pixel.r.toInt() << 16) | (pixel.g.toInt() << 8) | pixel.b.toInt();
      }
    }

    final backgroundColors = _estimateBackgroundColors(
      pixels,
      width,
      height,
    );
    final layers = <int, _ColorLayer>{};
    for (var y = 0; y < height; y++) {
      for (var x = 0; x < width; x++) {
        final color = pixels[y * width + x];
        if (color == backgroundColors[x]) continue;
        layers.putIfAbsent(color, () => _ColorLayer(color)).add(x, y);
      }
    }

    final strongLayers = layers.values
        .where(_ColorLayer.isGlyphLike)
        .toList(growable: false);
    final primaryLayers = <_ColorLayer>[];
    for (final layer in strongLayers) {
      final isShadow = strongLayers.any(
        (other) => !identical(other, layer) && layer.isShadowedBy(other),
      );
      if (!isShadow) primaryLayers.add(layer);
    }

    final matches = <CaptchaGlyphMatch>[];
    for (final layer in primaryLayers) {
      final match = _matchLayer(layer, pixels, width, height);
      if (match == null) continue;
      matches.add(
        CaptchaGlyphMatch(
          character: match.template.character,
          left: layer.minX,
          top: layer.minY,
          width: layer.width,
          height: layer.height,
          pixelCount: layer.pixelCount,
          score: match.score,
        ),
      );
    }

    // Noise can pass the shape guard very occasionally. Keep the four best
    // matches instead of allowing a five-character result.
    final selected = matches.length > characterCount
        ? (List<CaptchaGlyphMatch>.of(matches)
                ..sort((left, right) => right.score.compareTo(left.score)))
              .take(characterCount)
              .toList()
        : matches;
    selected.sort((left, right) {
      final byX = left.left.compareTo(right.left);
      return byX != 0 ? byX : left.top.compareTo(right.top);
    });
    return CaptchaRecognition(List.unmodifiable(selected));
  }

  static List<int> _estimateBackgroundColors(
    Uint32List pixels,
    int width,
    int height,
  ) {
    final columns = <Map<int, int>>[];
    final modes = <_ColumnMode>[];
    for (var x = 0; x < width; x++) {
      final counts = <int, int>{};
      for (var y = 0; y < height; y++) {
        final color = pixels[y * width + x];
        counts[color] = (counts[color] ?? 0) + 1;
      }
      var modeColor = 0;
      var modeCount = -1;
      for (final entry in counts.entries) {
        if (entry.value > modeCount) {
          modeColor = entry.key;
          modeCount = entry.value;
        }
      }
      columns.add(counts);
      modes.add(_ColumnMode(modeColor, modeCount));
    }

    var sampleColumns = <int>[
      for (var x = 0; x < width; x++)
        if (modes[x].count >= height * 0.6) x,
    ];
    if (sampleColumns.length < 2) {
      sampleColumns = List<int>.generate(width, (x) => x);
    }

    var fits = _fitBackground(modes, sampleColumns);
    for (var pass = 0; pass < 4; pass++) {
      final kept = <int>[];
      for (final x in sampleColumns) {
        final color = modes[x].color;
        final predictedRed = fits[0].at(x);
        final predictedGreen = fits[1].at(x);
        final predictedBlue = fits[2].at(x);
        final residual = math.max(
          (predictedRed - ((color >> 16) & 0xff)).abs(),
          math.max(
            (predictedGreen - ((color >> 8) & 0xff)).abs(),
            (predictedBlue - (color & 0xff)).abs(),
          ),
        );
        if (residual <= 2.5) kept.add(x);
      }
      if (kept.length == sampleColumns.length || kept.length < 2) break;
      sampleColumns = kept;
      fits = _fitBackground(modes, sampleColumns);
    }

    final backgrounds = <int>[];
    for (var x = 0; x < width; x++) {
      final red = _byte(fits[0].at(x));
      final green = _byte(fits[1].at(x));
      final blue = _byte(fits[2].at(x));
      var background = (red << 16) | (green << 8) | blue;
      var bestCount = -1;
      var bestDistance = 1 << 30;
      for (final entry in columns[x].entries) {
        final distance = _colorDistance(entry.key, red, green, blue);
        if (distance <= 3 &&
            (entry.value > bestCount ||
                (entry.value == bestCount && distance < bestDistance))) {
          background = entry.key;
          bestCount = entry.value;
          bestDistance = distance;
        }
      }
      backgrounds.add(background);
    }
    return backgrounds;
  }

  static List<_LinearFit> _fitBackground(
    List<_ColumnMode> modes,
    List<int> sampleColumns,
  ) {
    return List<_LinearFit>.generate(3, (channel) {
      final xs = sampleColumns;
      final ys = [
        for (final x in sampleColumns)
          (modes[x].color >> (16 - channel * 8)) & 0xff,
      ];
      var sumX = 0.0;
      var sumY = 0.0;
      var sumXY = 0.0;
      var sumXX = 0.0;
      for (var i = 0; i < xs.length; i++) {
        sumX += xs[i];
        sumY += ys[i];
        sumXY += xs[i] * ys[i];
        sumXX += xs[i] * xs[i];
      }
      final count = xs.length;
      final denominator = count * sumXX - sumX * sumX;
      if (denominator == 0) {
        return _LinearFit(0, sumY / count);
      }
      final slope = (count * sumXY - sumX * sumY) / denominator;
      return _LinearFit(slope, (sumY - slope * sumX) / count);
    }, growable: false);
  }

  static int _byte(double value) => math.max(
    0,
    math.min(255, value.round()),
  );

  static int _colorDistance(int color, int red, int green, int blue) {
    final redDistance = (((color >> 16) & 0xff) - red).abs();
    final greenDistance = (((color >> 8) & 0xff) - green).abs();
    final blueDistance = ((color & 0xff) - blue).abs();
    return math.max(
      redDistance,
      math.max(greenDistance, blueDistance),
    );
  }

  static _TemplateMatch? _matchLayer(
    _ColorLayer layer,
    Uint32List pixels,
    int width,
    int height,
  ) {
    final rows = List<String>.generate(layer.height, (row) {
      return String.fromCharCodes(
        List<int>.generate(layer.width, (column) {
          final x = layer.minX + column;
          final y = layer.minY + row;
          return pixels[y * width + x] == layer.color ? 35 : 46;
        }),
      );
    });
    final exact = _templatesByBitmap[rows.join('\n')];
    if (exact != null) return _TemplateMatch(exact, 1);

    _TemplateMatch? best;
    for (final template in _templates) {
      final score = _bestShiftedScore(
        layer,
        template,
        pixels,
        width,
        height,
      );
      if (best == null || score > best.score) {
        best = _TemplateMatch(template, score);
      }
    }
    return best != null && best.score >= minimumMatchScore ? best : null;
  }

  static double _bestShiftedScore(
    _ColorLayer layer,
    _GlyphTemplate template,
    Uint32List pixels,
    int width,
    int height,
  ) {
    var best = 0.0;
    final denominator = layer.pixelCount + template.pixelCount;
    for (var offsetY = -2; offsetY <= 2; offsetY++) {
      for (var offsetX = -2; offsetX <= 2; offsetX++) {
        var intersection = 0;
        final originX = layer.minX + offsetX;
        final originY = layer.minY + offsetY;
        for (var y = 0; y < template.height; y++) {
          final pixelY = originY + y;
          if (pixelY < 0 || pixelY >= height) continue;
          for (var x = 0; x < template.width; x++) {
            final pixelX = originX + x;
            if (pixelX < 0 || pixelX >= width) continue;
            if (template.cells[y * template.width + x] &&
                pixels[pixelY * width + pixelX] == layer.color) {
              intersection++;
            }
          }
        }
        final score = 2 * intersection / denominator;
        if (score > best) best = score;
      }
    }
    return best;
  }
}

class _GlyphTemplate {
  _GlyphTemplate({
    required this.character,
    required this.width,
    required this.height,
    required this.cells,
    required this.pixelCount,
  });

  factory _GlyphTemplate.fromRows(String character, List<String> rows) {
    final occupiedRows = rows.where((row) => row.contains('#'));
    final minX = occupiedRows
        .map((row) => row.indexOf('#'))
        .reduce((left, right) => math.min(left, right));
    final maxX = occupiedRows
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
      character: character,
      width: maxX - minX + 1,
      height: maxY - minY + 1,
      cells: List.unmodifiable(cells),
      pixelCount: cells.where((cell) => cell).length,
    );
  }

  final String character;
  final int width;
  final int height;
  final List<bool> cells;
  final int pixelCount;

  String get bitmapKey {
    return List<String>.generate(height, (y) {
      return String.fromCharCodes(
        List<int>.generate(width, (x) {
          return cells[y * width + x] ? 35 : 46;
        }),
      );
    }).join('\n');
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

  double get density => pixelCount / (width * height);

  /// Noise dots are tiny and most polylines are long and thin. A primary or
  /// shadow glyph layer is compact, covers at least 30% of its bounds, and
  /// has at least 18 pixels visible.
  static bool isGlyphLike(_ColorLayer layer) {
    return layer.pixelCount >= 18 &&
        layer.width <= 10 &&
        layer.height <= 12 &&
        layer.density >= 0.3;
  }

  /// Whether [other] is the larger, slightly shifted copy of this layer.
  bool isShadowedBy(_ColorLayer other) {
    if (other.pixelCount <= pixelCount) return false;
    if ((other.width - width).abs() > 2 || (other.height - height).abs() > 2) {
      return false;
    }
    if ((other.minX - minX).abs() > 3 || (other.minY - minY).abs() > 3) {
      return false;
    }
    if (other.minX == minX && other.minY == minY) return false;
    final overlapWidth = math.max(
      0,
      math.min(other.maxX, maxX) - math.max(other.minX, minX) + 1,
    );
    final overlapHeight = math.max(
      0,
      math.min(other.maxY, maxY) - math.max(other.minY, minY) + 1,
    );
    return overlapWidth * overlapHeight >= 0.5 * width * height;
  }

  void add(int x, int y) {
    if (x < minX) minX = x;
    if (x > maxX) maxX = x;
    if (y < minY) minY = y;
    if (y > maxY) maxY = y;
    pixelCount++;
  }
}

class _ColumnMode {
  const _ColumnMode(this.color, this.count);

  final int color;
  final int count;
}

class _LinearFit {
  const _LinearFit(this.slope, this.intercept);

  final double slope;
  final double intercept;

  double at(int x) => slope * x + intercept;
}

class _TemplateMatch {
  const _TemplateMatch(this.template, this.score);

  final _GlyphTemplate template;
  final double score;
}
