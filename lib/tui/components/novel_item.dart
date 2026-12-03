import 'package:bili_novel_packer/light_novel/base/light_novel_model.dart';
import 'package:bili_novel_packer/tui/components/spinner.dart';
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
              ? RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(text: _novel!.title),
                      TextSpan(
                        text: "(${_novel!.url})",
                        style: TextStyle(color: theme.outlineVariant),
                      ),
                    ],
                  ),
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
      indicator = Text("●");
    } else {
      indicator = Spinner();
    }
    //
    return Row(
      children: [
        Text(hasNext ? "├─" : "└─"),
        SizedBox(width: 1),
        indicator,
        SizedBox(width: 1),
        Text(progress.volume.volumeName),
        Text(" · "),
        if (progress.running)
          Text("${progress.resolvedChapters}/${progress.totalChapters}章"),
        if (progress.waiting) Text("等待中"),
        if (progress.finished) Text("已完成"),
        if (progress.hasErr) Text("错误"),
      ],
    );
  }

  Component _combineProgress(BuildContext context) {
    var cp = progress.combineProgress!;
    return Column(
      children: [
        Row(
          children: [
            Text("└─"),
            SizedBox(width: 1),
            Text("分卷合并"),
            SizedBox(width: 1),
            Text("(${cp.resolvedVolumes}/${cp.totalVolumes}卷)"),
            Text(" · "),
            if (!cp.finished) ...[
              Text(cp.currentVolume.volumeName),
              Text(" · "),
              Text("${cp.volumeResolvedChapters}/${cp.volumeTotalChapters}章"),
            ] else if (progress.error == null)
              Text("已完成")
            else
              Text("错误"),
          ],
        ),
      ],
    );
  }
}
