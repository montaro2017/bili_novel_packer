import 'dart:collection';

import 'package:bili_novel_packer/light_novel/base/light_novel_model.dart';
import 'package:bili_novel_packer/light_novel/base/light_novel_source.dart';
import 'package:bili_novel_packer/novel_packer/novel_packer.dart';
import 'package:bili_novel_packer/pack_settings.dart';
import 'package:nocterm/nocterm.dart';

typedef PackSettingsResolver =
    Future<(List<Volume>, PackSettings?)> Function(
      Novel novel,
      Catalog catalog,
    );

class _SimpleValueListenable extends Listenable {
  final List<VoidCallback> _listeners = [];

  @override
  void addListener(VoidCallback listener) {
    _listeners.add(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    _listeners.remove(listener);
  }

  void notify() {
    for (final listener in List.of(_listeners)) {
      listener();
    }
  }

  void dispose() {
    _listeners.clear();
  }
}

class PackController extends _SimpleValueListenable {
  final List<PackProgress> _finished = [];
  PackProgress? _running;
  final Queue<NovelLink> _queue = Queue();
  final PackSettingsResolver resolver;

  bool get running => _running != null;

  List<PackProgress> get visibleProgresses => [..._finished, ?_running];

  int get queueSize => _queue.length;

  PackController({
    required this.resolver,
  });

  void enqueue(NovelLink link) {
    _queue.add(link);
    _startNextIfIdle();
  }

  void enqueueAll(List<NovelLink> links) {
    _queue.addAll(links);
    _startNextIfIdle();
  }

  void _startNextIfIdle() {
    if (_running != null || _queue.isEmpty) {
      return;
    }
    var link = _queue.removeFirst();
    _runTask(link).then((progress) {
      _finished.add(progress);
      _running = null;
      notify();
      _startNextIfIdle();
    });
  }

  Future<PackProgress> _runTask(NovelLink link) async {
    NovelPacker packer = NovelPacker(link.source);
    PackTask task = PackTask.from(link);
    PackProgress progress = PackProgress(task: task, phase: .start);

    _running = progress;
    notify();

    var url = link.url;
    var source = link.source;
    // 1. 获取详情
    progress.phase = .fetchNovel;
    progress.notify();
    var novel = await source.getNovel(url);

    // 2. 获取目录
    task.novel = novel;
    progress.phase = .fetchCatalog;
    progress.notify();
    var catalog = await source.getNovelCatalog(novel);

    // 3. 获取配置
    var (volumes, settings) = await resolver.call(novel, catalog);
    task.settings = settings;
    if (settings == null) {
      progress.phase = .cancelled;
      progress.notify();
      return progress;
    }

    // 4. 开始打包
    progress.phase = .packing;
    progress.notify();
    if (!settings.combineVolume || volumes.length == 1) {
      await _packVolumes(packer, source, progress, volumes, settings);
    } else {
      await _packCombine(packer, novel, source, progress, volumes, settings);
    }
    notify();
    return progress;
  }

  Future<void> _packVolumes(
    NovelPacker packer,
    LightNovelSource source,
    PackProgress progress,
    List<Volume> volumes,
    PackSettings settings,
  ) async {
    progress.volumeProgresses = volumes.map((v) {
      return VolumeProgress(volume: v);
    }).toList();
    progress.notify();

    for (final vp in progress.volumeProgresses) {
      var volume = vp.volume;
      try {
        vp.waiting = false;
        progress.notify();
        await packer.packVolume(
          source: source,
          volume: volume,
          settings: settings,
          onProgress: (p) {
            if (p.phase == .resolvedChapter) {
              vp.resolvedChapters++;
              progress.notify();
            } else if (p.phase == .error) {
              vp.error = p.error.toString();
              progress.notify();
            } else if (p.phase == .completed) {
              vp.path = p.path;
              progress.notify();
            }
          },
        );
      } catch (e) {
        vp.error = e.toString();
        progress.notify();
      }
    }
    progress.phase = .completed;
    progress.notify();
  }

  Future<void> _packCombine(
    NovelPacker packer,
    Novel novel,
    LightNovelSource source,
    PackProgress progress,
    List<Volume> volumes,
    PackSettings settings,
  ) async {
    try {
      var cp = CombineProgress(
        totalVolumes: volumes.length,
        currentVolume: volumes.first,
      );
      progress.combineProgress = cp;
      progress.notify();
      await packer.packCombine(
        source: source,
        novel: novel,
        volumes: volumes,
        settings: settings,
        onProgress: (p) {
          if (p.phase == .resolvedChapter) {
            cp.volumeResolvedChapters++;
            progress.notify();
          } else if (p.phase == .resolvingVolume) {
            cp.currentVolume = p.volume!;
            cp.volumeResolvedChapters = 0;
            progress.notify();
          } else if (p.phase == .resolvedVolume) {
            cp.resolvedVolumes++;
            progress.notify();
          } else if (p.phase == .completed) {
            cp.path = p.path;
            progress.notify();
          }
        },
      );
      progress.phase = .completed;
      progress.notify();
    } catch (e) {
      progress.phase = .error;
      progress.error = e.toString();
      progress.notify();
    }
  }
}

class PackTask {
  Novel? novel;
  final String url;
  final LightNovelSource source;
  List<Volume>? volumes;
  PackSettings? settings;

  PackTask.from(NovelLink link) : url = link.url, source = link.source;
}

class NovelLink {
  const NovelLink(this.url, this.source);

  final String url;
  final LightNovelSource source;
}

class PackProgress extends _SimpleValueListenable {
  PackTask task;
  PackPhase phase;
  String? warning;
  String? error;
  List<VolumeProgress> volumeProgresses;
  CombineProgress? combineProgress;

  PackSettings? get settings => task.settings;

  PackProgress({
    required this.task,
    required this.phase,
    this.warning,
    this.error,
  }) : volumeProgresses = [];
}

class VolumeProgress {
  final Volume volume;
  int resolvedChapters;
  String? warning;
  String? error;
  bool waiting;
  String? path;

  int get totalChapters => volume.chapters.length;

  bool get finished => !hasErr && resolvedChapters == totalChapters;

  bool get hasErr => error != null;

  bool get running => !waiting && !finished && !hasErr;

  VolumeProgress({
    required this.volume,
    this.resolvedChapters = 0,
    this.warning,
    this.error,
    this.waiting = true,
  });
}

class CombineProgress {
  final int totalVolumes;
  int resolvedVolumes;

  Volume currentVolume;

  int get volumeTotalChapters => currentVolume.chapters.length;

  int volumeResolvedChapters;

  bool get finished => resolvedVolumes == totalVolumes;

  String? path;

  CombineProgress({
    required this.totalVolumes,
    required this.currentVolume,
    this.resolvedVolumes = 0,
    this.volumeResolvedChapters = 0,
  });
}

enum PackPhase {
  start,
  fetchNovel,
  fetchCatalog,
  packing,
  completed,
  cancelled,
  error,
}
