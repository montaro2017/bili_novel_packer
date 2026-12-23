import 'package:bili_novel_packer/light_novel/base/light_novel_model.dart';

class PackVolumeProgress {
  const PackVolumeProgress({
    required this.phase,
    this.chapter,
    this.imageUrl,
    this.error,
    this.path,
  });

  final PackVolumePhase phase;
  final Chapter? chapter;
  final String? imageUrl;
  final dynamic error;
  final String? path;
}

enum PackVolumePhase {
  start,
  resolvingChapter,
  resolvedChapter,
  resolvingImage,
  resolvedImage,
  error,
  completed,
}

class CombineVolumeProgress {
  const CombineVolumeProgress({
    required this.phase,
    this.volume,
    this.chapter,
    this.path,
  });

  final CombineVolumePhase phase;
  final Volume? volume;
  final Chapter? chapter;
  final String? path;
}

enum CombineVolumePhase {
  start,
  resolvingVolume,
  resolvedVolume,
  resolvingChapter,
  resolvedChapter,
  resolvingImage,
  resolvedImage,
  error,
  completed,
}
