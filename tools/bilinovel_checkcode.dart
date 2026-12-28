import 'dart:io';

import 'package:bili_novel_packer/light_novel/bili_novel/bili_novel_captcha_recognizer.dart';
import 'package:path/path.dart' as path;

const _dataDirectory = 'tools/bilinovel-checkcodes';
const _usage =
    'Usage: dart run tools/bilinovel_checkcode.dart '
    '[--rename | --csv] [directory]';

void main(List<String> arguments) {
  if (arguments.any((argument) => argument == '--help' || argument == '-h')) {
    stdout.writeln(_usage);
    return;
  }

  final options = _parseOptions(arguments);
  if (options == null) {
    exitCode = 64;
    return;
  }

  final directory = Directory(options.directory);
  if (!directory.existsSync()) {
    stderr.writeln('Directory not found: ${directory.path}');
    exitCode = 66;
    return;
  }

  final files =
      directory
          .listSync()
          .whereType<File>()
          .where((file) => path.extension(file.path).toLowerCase() == '.png')
          .toList()
        ..sort((left, right) => left.path.compareTo(right.path));

  if (files.isEmpty) {
    stderr.writeln('No PNG images found in ${directory.path}.');
    return;
  }

  final recognizer = BiliNovelCaptchaRecognizer();
  final plans = <_RenamePlan>[];
  final rows = <_RecognitionRow>[];
  var hasErrors = false;

  // Recognize and validate every file first. No file is renamed until all of
  // them have passed, so one bad image cannot leave a half-renamed directory.
  for (final file in files) {
    final sourceName = path.basename(file.path);
    try {
      final result = recognizer.recognizeFile(file.path);
      if (!result.isComplete) {
        stderr.writeln(
          '$sourceName: expected ${BiliNovelCaptchaRecognizer.characterCount} '
          'characters, matched ${result.glyphs.length}.',
        );
        hasErrors = true;
        continue;
      }

      rows.add(
        _RecognitionRow(
          sourceName,
          result.code,
          result.confidence,
        ),
      );
      stdout.writeln(
        '$sourceName,${result.code},${result.confidence.toStringAsFixed(4)}',
      );

      final targetPath = path.join(
        directory.path,
        '${result.code}${path.extension(file.path)}',
      );
      plans.add(
        _RenamePlan(
          source: file,
          targetPath: targetPath,
          sourceName: sourceName,
          targetName: path.basename(targetPath),
        ),
      );
    } on Exception catch (error) {
      stderr.writeln('$sourceName: $error');
      hasErrors = true;
    }
  }

  if (hasErrors) {
    stderr.writeln('Recognition failed; no files were written.');
    exitCode = 1;
    return;
  }

  if (options.writeCsv) {
    final csv = StringBuffer('file,code,confidence\n');
    for (final row in rows) {
      csv.writeln(
        '${row.fileName},${row.code},${row.confidence.toStringAsFixed(4)}',
      );
    }
    final csvFile = File(path.join(directory.path, 'recognition_results.csv'));
    try {
      csvFile.writeAsStringSync(csv.toString());
      stderr.writeln('Wrote ${csvFile.path}.');
    } on FileSystemException catch (error) {
      stderr.writeln('${csvFile.path}: ${error.message}');
      exitCode = 1;
      return;
    }
  }

  if (!options.rename) return;

  // Detect duplicate target names and pre-existing files before touching disk.
  final sourcesByTarget = <String, List<String>>{};
  for (final plan in plans) {
    sourcesByTarget
        .putIfAbsent(plan.targetPath.toLowerCase(), () => [])
        .add(plan.sourceName);
  }

  for (final entry in sourcesByTarget.entries) {
    if (entry.value.length < 2) continue;
    stderr.writeln(
      'Target name conflict: ${path.basename(entry.key)} '
      'would be used by ${entry.value.join(', ')}.',
    );
    hasErrors = true;
  }

  for (final plan in plans) {
    if (plan.isAlreadyNamed) continue;
    if (File(plan.targetPath).existsSync()) {
      stderr.writeln(
        'Target already exists: ${plan.targetName} '
        '(from ${plan.sourceName}).',
      );
      hasErrors = true;
    }
  }

  if (hasErrors) {
    stderr.writeln('Name conflicts found; no files were renamed.');
    exitCode = 1;
    return;
  }

  var renamed = 0;
  for (final plan in plans) {
    if (plan.isAlreadyNamed) {
      stdout.writeln('${plan.sourceName} -> already named, skipped');
      continue;
    }
    try {
      plan.source.renameSync(plan.targetPath);
      stdout.writeln('${plan.sourceName} -> ${plan.targetName}');
      renamed++;
    } on FileSystemException catch (error) {
      stderr.writeln('${plan.sourceName}: ${error.message}');
      hasErrors = true;
    }
  }

  stderr.writeln('Renamed $renamed of ${plans.length} image(s).');
  if (hasErrors) exitCode = 1;
}

_Options? _parseOptions(List<String> arguments) {
  var rename = false;
  var writeCsv = false;
  String? directory;

  for (final argument in arguments) {
    switch (argument) {
      case '--rename':
        rename = true;
        break;
      case '--csv':
        writeCsv = true;
        break;
      case '--help' || '-h':
        stdout.writeln(_usage);
        return null;
      default:
        if (argument.startsWith('-')) {
          stderr.writeln('Unknown option: $argument');
          return null;
        }
        if (directory != null) {
          stderr.writeln('Expected at most one directory argument.');
          return null;
        }
        directory = argument;
        break;
    }
  }

  if (rename && writeCsv) {
    stderr.writeln('Use either --rename or --csv, not both.');
    return null;
  }

  return _Options(
    directory: directory ?? _dataDirectory,
    rename: rename,
    writeCsv: writeCsv,
  );
}

class _Options {
  const _Options({
    required this.directory,
    required this.rename,
    required this.writeCsv,
  });

  final String directory;
  final bool rename;
  final bool writeCsv;
}

class _RecognitionRow {
  const _RecognitionRow(this.fileName, this.code, this.confidence);

  final String fileName;
  final String code;
  final double confidence;
}

class _RenamePlan {
  const _RenamePlan({
    required this.source,
    required this.targetPath,
    required this.sourceName,
    required this.targetName,
  });

  final File source;
  final String targetPath;
  final String sourceName;
  final String targetName;

  bool get isAlreadyNamed =>
      source.path.toLowerCase() == targetPath.toLowerCase();
}
