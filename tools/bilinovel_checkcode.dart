import 'dart:io';

import 'package:bili_novel_packer/light_novel/bili_novel/bili_novel_captcha_recognizer.dart';
import 'package:path/path.dart' as path;

const _dataDirectory = 'tools/bilinovel-checkcodes';

void main() {
  final directory = Directory(_dataDirectory);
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
  var hasErrors = false;

  // Recognize and validate every file first. No file is renamed until all of
  // them have passed, so one bad image cannot leave a half-renamed directory.
  for (final file in files) {
    final sourceName = path.basename(file.path);
    try {
      final result = recognizer.recognizeFile(file.path);
      if (!result.isComplete) {
        stderr.writeln(
          '$sourceName: expected ${BiliNovelCaptchaRecognizer.digitCount} '
          'digits, matched ${result.glyphs.length}.',
        );
        hasErrors = true;
        continue;
      }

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
    stderr.writeln('Recognition failed; no files were renamed.');
    exitCode = 1;
    return;
  }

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
