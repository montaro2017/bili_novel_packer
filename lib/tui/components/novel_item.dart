import 'dart:convert';
import 'dart:io';

import 'package:bili_novel_packer/light_novel/base/light_novel_model.dart';
import 'package:bili_novel_packer/logger.dart';
import 'package:bili_novel_packer/tui/components/clickable.dart';
import 'package:bili_novel_packer/tui/components/marquee.dart';
import 'package:bili_novel_packer/tui/components/spinner.dart';
import 'package:bili_novel_packer/tui/components/wrap.dart';
import 'package:bili_novel_packer/tui/pack_controller.dart';
import 'package:nocterm/nocterm.dart';

class NovelItem extends StatelessComponent {
  final PackProgress progress;

  PackTask get _task => progress.task;

  Novel? get _novel => _task.novel;

  PackPhase get _phase => progress.phase;

  const NovelItem({
    required this.progress,
  });

  @override
  Component build(BuildContext context) {
    return ListenableBuilder(
      listenable: progress,
      builder: (BuildContext context, Component? child) {
        return Column(
          children: [
            _title(context),
            Padding(
              padding: EdgeInsets.only(left: 2),
              child: _detail(context),
            ),
          ],
        );
      },
    );
  }

  Component _title(BuildContext context) {
    var theme = TuiTheme.of(context);
    Component indicator = switch (_phase) {
      .start => Text("●", style: TextStyle(color: theme.outlineVariant)),
      .fetchNovel || .fetchCatalog || .packing => Spinner(color: theme.primary),
      .completed => Text("●", style: TextStyle(color: theme.success)),
      .error || .cancelled => Text("●", style: TextStyle(color: theme.error)),
    };
    return Row(
      crossAxisAlignment: .start,
      children: [
        indicator,
        SizedBox(width: 1),
        Expanded(
          child: _novel != null
              ? Row(
                  children: [
                    Flexible(
                      flex: 3,
                      child: Marquee(
                        child: Text(_novel!.title),
                      ),
                    ),
                    Flexible(
                      flex: 1,
                      child: Text(
                        softWrap: false,
                        "(${_novel!.url})",
                        style: TextStyle(color: theme.outlineVariant),
                      ),
                    ),
                  ],
                )
              : Text(_task.url),
        ),
      ],
    );
  }

  Component _detail(BuildContext context) {
    if (progress.phase == .fetchNovel || progress.phase == .fetchCatalog) {
      return _prepareDetail(context);
    }
    if (progress.phase == .cancelled) {
      return _cancelledDetail(context);
    }
    return _progressDetail(context);
  }

  Component _prepareDetail(BuildContext context) {
    String status = switch (progress.phase) {
      .fetchNovel => "获取详情",
      .fetchCatalog => "获取目录",
      _ => "",
    };
    return Row(
      crossAxisAlignment: .start,
      children: [
        Text("└─ "),
        Text(status),
        Spinner(dots: [".", ".", "..", "..", "...", "..."]),
      ],
    );
  }

  Component _cancelledDetail(BuildContext context) {
    var theme = TuiTheme.of(context);
    return Row(
      crossAxisAlignment: .start,
      children: [
        Text("└─ "),
        Text(
          "已取消",
          style: TextStyle(color: theme.error),
        ),
      ],
    );
  }

  Component _progressDetail(BuildContext context) {
    if (!progress.settings!.combineVolume) {
      return _volumeProgresses(context);
    }
    return _combineProgress(context);
  }

  Component _volumeProgresses(BuildContext context) {
    var progresses = progress.volumeProgresses;
    List<Component> children = [];
    for (var i = 0; i < progresses.length; i++) {
      children.add(
        _volumeProgress(context, progresses[i], i < progresses.length - 1),
      );
    }
    return Column(
      children: children,
    );
  }

  Component _volumeProgress(
    BuildContext context,
    VolumeProgress progress,
    bool hasNext,
  ) {
    TuiThemeData theme = TuiTheme.of(context);
    Component indicator;
    if (progress.finished) {
      indicator = Text("●", style: TextStyle(color: theme.success));
    } else if (progress.hasErr) {
      indicator = Text("●", style: TextStyle(color: theme.error));
    } else if (progress.waiting) {
      indicator = Text("●", style: TextStyle(color: theme.outlineVariant));
    } else {
      indicator = Spinner(color: theme.primary);
    }
    //
    return Column(
      children: [
        Row(
          children: [
            Text(hasNext ? "├─" : "└─"),
            SizedBox(width: 1),
            indicator,
            SizedBox(width: 1),
            Flexible(
              child: Marquee(
                child: Text(
                  progress.volume.volumeName,
                  style: TextStyle(
                    color: progress.waiting ? theme.outlineVariant : null,
                  ),
                ),
              ),
            ),
            Text(
              " · ",
              style: TextStyle(
                color: progress.waiting ? theme.outlineVariant : null,
              ),
            ),
            if (progress.running)
              Text("${progress.resolvedChapters}/${progress.totalChapters}章"),
            if (progress.waiting)
              Text("等待中", style: TextStyle(color: theme.outlineVariant)),
            if (progress.finished) Text("已完成"),
            if (progress.hasErr) Text("错误"),
          ],
        ),
        if (progress.path != null)
          Row(
            children: [
              if (hasNext) ...[
                Text("│"),
                SizedBox(width: 4),
                Text("文件："),
              ] else ...[
                SizedBox(width: 5),
                Text("文件："),
              ],
              Flexible(
                child: Marquee(
                  child: Clickable(
                    builder: (hover) => Text(
                      progress.path!,
                      style: TextStyle(
                        decoration: hover ? TextDecoration.underline : null,
                      ),
                    ),
                    onClick: () => _revealFile(progress.path!),
                  ),
                ),
              ),
            ],
          ),
        if (progress.error != null)
          Wrap(
            children: [
              SizedBox(width: 5),
              Text(
                progress.error!,
                maxLines: 3,
                style: TextStyle(color: theme.error),
              ),
            ],
          ),
      ],
    );
  }

  Component _combineProgress(BuildContext context) {
    var theme = TuiTheme.of(context);
    Component indicator = switch (_phase) {
      .start => Text("●", style: TextStyle(color: theme.outlineVariant)),
      .fetchNovel || .fetchCatalog || .packing => Spinner(color: theme.primary),
      .completed => Text("●", style: TextStyle(color: theme.success)),
      .error || .cancelled => Text("●", style: TextStyle(color: theme.error)),
    };
    var cp = progress.combineProgress!;
    return Column(
      children: [
        Row(
          children: [
            Text("└─"),
            SizedBox(width: 1),
            indicator,
            SizedBox(width: 1),
            Text("分卷合并"),
            SizedBox(width: 1),
            Text("(${cp.resolvedVolumes}/${cp.totalVolumes}卷)"),
            Text(" · "),
            if (!cp.finished) ...[
              Flexible(
                child: Marquee(
                  child: Text(cp.currentVolume.volumeName),
                ),
              ),
              Text(" · "),
              Text("${cp.volumeResolvedChapters}/${cp.volumeTotalChapters}章"),
            ] else if (progress.error == null)
              Text("已完成")
            else
              Text("错误"),
          ],
        ),
        if (cp.path != null)
          Row(
            children: [
              SizedBox(width: 5),
              Text("文件："),
              Flexible(
                child: Marquee(
                  child: Clickable(
                    builder: (hover) => Text(
                      cp.path!,
                      style: TextStyle(
                        decoration: hover ? TextDecoration.underline : null,
                      ),
                    ),
                    onClick: () => _revealFile(cp.path!),
                  ),
                ),
              ),
            ],
          ),
        if (progress.error != null)
          Wrap(
            children: [
              SizedBox(width: 5),
              Text(
                progress.error!,
                maxLines: 3,
                style: TextStyle(color: theme.error),
              ),
            ],
          ),
      ],
    );
  }
}

Future<void> _revealFile(String path) async {
  try {
    final file = File(path).absolute;
    if (Platform.isWindows) {
      await Process.start('explorer.exe', ['/select,', file.path]);
      return;
    }
    if (Platform.isMacOS) {
      await _runChecked('/usr/bin/open', ['-R', file.path]);
      return;
    }
    if (Platform.isLinux) {
      try {
        await _runChecked('gdbus', [
          'call',
          '--session',
          '--dest',
          'org.freedesktop.FileManager1',
          '--object-path',
          '/org/freedesktop/FileManager1',
          '--method',
          'org.freedesktop.FileManager1.ShowItems',
          jsonEncode([file.uri.toString()]),
          "''",
        ]);
        return;
      } on ProcessException {
        await _runChecked('xdg-open', [file.parent.path]);
        return;
      }
    }
  } catch (e) {
    logger.e(e);
  }
}

Future<void> _runChecked(String executable, List<String> arguments) async {
  final result = await Process.run(executable, arguments);
  if (result.exitCode != 0) {
    throw ProcessException(
      executable,
      arguments,
      result.stderr.toString(),
      result.exitCode,
    );
  }
}
