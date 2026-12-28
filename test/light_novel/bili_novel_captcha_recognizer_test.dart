import 'dart:io';
import 'dart:typed_data';

import 'package:bili_novel_packer/light_novel/bili_novel/bili_novel_captcha_recognizer.dart';
import 'package:path/path.dart' as path;
import 'package:test/test.dart';

const _sampleDirectory = 'tools/bilinovel-checkcodes';

const _expectedCodes = <String, String>{
  '001.png': 'ua2h',
  '002.png': 'ljwl',
  '003.png': 'ci8a',
  '004.png': 'vusl',
  '005.png': 'pmlg',
  '006.png': 'itx8',
  '007.png': '6uh9',
  '008.png': '29zp',
  '009.png': 'ijij',
  '010.png': 'lp7q',
  '011.png': '1zsg',
  '012.png': '2fcd',
  '013.png': 'pia0',
  '014.png': 'a0pw',
  '015.png': 'zota',
  '016.png': 'vv69',
  '017.png': '6l33',
  '018.png': '1mfk',
  '019.png': '7boj',
  '020.png': '4aex',
  '021.png': '8kry',
  '022.png': 'k28x',
  '023.png': 'ed6l',
  '024.png': 'gxbn',
  '025.png': 'sh2m',
  '026.png': '7wup',
  '027.png': '7l2v',
  '028.png': 'a9iu',
  '029.png': 'vkd4',
  '030.png': 'q8ng',
  '031.png': '95lt',
  '032.png': 'nohk',
  '033.png': '3uia',
  '034.png': '45ma',
  '035.png': 'hp0r',
  '036.png': '1x6h',
  '037.png': 'nfi7',
  '038.png': 'tgw6',
  '039.png': 'qsz0',
  '040.png': '2kd5',
  '041.png': '7kzh',
  '042.png': '6yiv',
  '043.png': '3sm2',
  '044.png': 'dsun',
  '045.png': 'tsiz',
  '046.png': 'gg5z',
  '047.png': 'csdw',
  '048.png': 'g6wp',
  '049.png': 'i0ix',
  '050.png': '98b7',
  '051.png': 'o900',
  '052.png': 'n2ax',
  '053.png': '7mtr',
  '054.png': 'rd1f',
  '055.png': 'pppe',
  '056.png': 'ny0x',
  '057.png': 'wa4a',
  '058.png': '4of2',
  '059.png': 'ijrv',
  '060.png': 'cng1',
  '061.png': 'sdxu',
  '062.png': 'hoy8',
  '063.png': 'jbli',
  '064.png': 'wjsl',
  '065.png': 'wdtd',
  '066.png': 'b0wb',
  '067.png': 'am0w',
  '068.png': 'f9oi',
  '069.png': 'gy9m',
  '070.png': 'rjs6',
  '071.png': 'agzn',
  '072.png': 'm2th',
  '073.png': 'y2xs',
  '074.png': 'wo9h',
  '075.png': '8vh8',
  '076.png': 'uud4',
  '077.png': 'rz45',
  '078.png': 'vi79',
  '079.png': 'bu3c',
  '080.png': '4s08',
  '081.png': '1yyt',
  '082.png': 'hbfd',
  '083.png': '2c9s',
  '084.png': 'sq5l',
  '085.png': '55u6',
  '086.png': '5pff',
  '087.png': 'madg',
  '088.png': '2739',
  '089.png': '61xk',
  '090.png': 'zc6m',
  '091.png': 'qz1p',
  '092.png': 'pgug',
  '093.png': 'b4z1',
  '094.png': 'kcha',
  '095.png': 'gyvq',
  '096.png': '5dd0',
  '097.png': 'bwpf',
  '098.png': 'uj7r',
  '099.png': '4o0q',
  '100.png': 'ar4c',
};

void main() {
  final recognizer = BiliNovelCaptchaRecognizer();

  test('recognizes representative lowercase letters and digits', () {
    const sampleNames = [
      '001.png',
      '004.png',
      '009.png',
      '022.png',
      '036.png',
      '047.png',
      '049.png',
      '083.png',
      '100.png',
    ];

    for (final name in sampleNames) {
      final result = recognizer.recognizeFile(
        path.join(_sampleDirectory, name),
      );
      expect(result.isComplete, isTrue, reason: name);
      expect(result.code, _expectedCodes[name], reason: name);
      expect(result.confidence, 1.0, reason: name);
      expect(
        result.glyphs,
        hasLength(BiliNovelCaptchaRecognizer.characterCount),
      );
    }
  });

  test('recognizes every image in the sample directory', () {
    final files =
        Directory(_sampleDirectory)
            .listSync()
            .whereType<File>()
            .where((file) => path.extension(file.path).toLowerCase() == '.png')
            .toList()
          ..sort((left, right) => left.path.compareTo(right.path));

    expect(files, hasLength(_expectedCodes.length));
    expect(
      files.map((file) => path.basename(file.path)).toSet(),
      equals(_expectedCodes.keys.toSet()),
    );

    for (final file in files) {
      final name = path.basename(file.path);
      final result = recognizer.recognizeFile(file.path);
      expect(result.isComplete, isTrue, reason: name);
      expect(result.code, _expectedCodes[name], reason: name);
      expect(result.code, matches(RegExp(r'^[a-z0-9]{4}$')), reason: name);
      expect(result.confidence, 1.0, reason: name);
      expect(
        result.glyphs,
        hasLength(BiliNovelCaptchaRecognizer.characterCount),
      );
    }
  });

  test('rejects an empty PNG payload', () {
    expect(
      () => recognizer.recognizePng(Uint8List(0)),
      throwsFormatException,
    );
  });
}
