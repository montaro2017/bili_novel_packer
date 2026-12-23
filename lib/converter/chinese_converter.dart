import 'package:bili_novel_packer/converter/s2t_dict.dart';
import 'package:bili_novel_packer/converter/t2s_dict.dart';

final _simplifiedToTraditional = _Converter(s2tDictMap);
final _traditionalToSimplified = _Converter(t2sDictMap);

String s2t(String text) => _simplifiedToTraditional.convert(text);

String t2s(String text) => _traditionalToSimplified.convert(text);

class _Converter {
  _Converter(this._dictionary) {
    for (final key in _dictionary.keys) {
      final first = key.codeUnitAt(0);
      if (key.length > (_maxLengths[first] ?? 0)) {
        _maxLengths[first] = key.length;
      }
    }
  }

  final Map<String, String> _dictionary;
  final Map<int, int> _maxLengths = {};

  String convert(String text) {
    final result = StringBuffer();
    var start = 0;
    while (start < text.length) {
      final first = text.codeUnitAt(start);
      final maxLength = _maxLengths[first] ?? 0;
      var end = (start + maxLength).clamp(start, text.length);

      // Prefer the longest dictionary match at this position.
      String? replacement;
      while (end > start) {
        replacement = _dictionary[text.substring(start, end)];
        if (replacement != null) break;
        end--;
      }

      if (replacement == null) {
        result.writeCharCode(first);
        start++;
      } else {
        result.write(replacement);
        start = end;
      }
    }
    return result.toString();
  }
}
