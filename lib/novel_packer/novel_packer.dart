import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:bili_novel_packer/assets/assets.dart';
import 'package:bili_novel_packer/converter/chinese_converter.dart';
import 'package:bili_novel_packer/epub_packer/epub_navigator_ncx.dart';
import 'package:bili_novel_packer/epub_packer/epub_packer.dart';
import 'package:bili_novel_packer/light_novel/base/light_novel_cover_detector.dart';
import 'package:bili_novel_packer/light_novel/base/light_novel_model.dart';
import 'package:bili_novel_packer/light_novel/base/light_novel_source.dart';
import 'package:bili_novel_packer/logger.dart';
import 'package:bili_novel_packer/novel_packer/pack_progress.dart';
import 'package:bili_novel_packer/pack_settings.dart';
import 'package:bili_novel_packer/util/html_util.dart';
import 'package:bili_novel_packer/util/sequence.dart';
import 'package:bili_novel_packer/util/volume_util.dart';
import 'package:html/dom.dart';

class NovelPacker {
  final LightNovelSource source;

  NovelPacker(this.source);

  Future<void> packVolume({
    required LightNovelSource source,
    required Volume volume,
    required PackSettings settings,
    void Function(PackVolumeProgress progress)? onProgress,
  }) async {
    onProgress?.call(PackVolumeProgress(phase: .start));
    EpubPacker packer = EpubPacker(_getEpubVolumeName(volume, settings));
    _fillEpubVolume(packer, volume, settings);
    if (settings.addTitle) {
      packer.addStylesheet(styleCss());
    }
    LightNovelCoverDetector detector = LightNovelCoverDetector();

    Sequence chapterSeq = Sequence();
    Sequence imageSeq = Sequence();
    for (var chapter in volume.chapters) {
      onProgress?.call(
        PackVolumeProgress(phase: .resolvingChapter, chapter: chapter),
      );
      var doc = await _resolveChapter(
        chapter: chapter,
        packer: packer,
        imageSeq: imageSeq,
        settings: settings,
        detector: detector,
      );
      _addTitle(
        doc,
        _chineseConvert(chapter.chapterName, settings.chineseConvert),
      );
      String html = _closeTag(doc);
      html = _appendXmlDeclare(html);
      String chapterId = chapterSeq.next.toString().padLeft(6, "0");
      packer.addChapter(
        name: "OEBPS/chapter$chapterId.xhtml",
        title: _chineseConvert(chapter.chapterName, settings.chineseConvert),
        chapterContent: _chineseConvert(html, settings.chineseConvert),
      );
      onProgress?.call(
        PackVolumeProgress(phase: .resolvedChapter, chapter: chapter),
      );
    }
    // 设置封面
    await _resolveCover(
      volume: volume,
      packer: packer,
      imageSeq: imageSeq,
      coverDetector: detector,
    );
    // 写出目标文件
    packer.pack();
    onProgress?.call(
      PackVolumeProgress(phase: .completed, path: packer.absolutePath),
    );
    logger.i("EPUB file: ${packer.absolutePath}\n");
  }

  (String, String) _getEpubVolumeTitle(Volume volume, PackSettings? settings) {
    var novel = volume.catalog.novel;
    var novelTitle = novel.title;
    var volumeName = volume.volumeName;
    String volumeTitle;
    if (volumeName.isEmpty) {
      volumeTitle = novelTitle;
    } else if (volumeName.startsWith(novelTitle)) {
      volumeTitle = volumeName;
    } else {
      volumeTitle = "$novelTitle $volumeName";
    }
    if (settings != null && settings.customTitle != null) {
      volumeTitle = volumeTitle.replaceFirst(novelTitle, settings.customTitle!);
    } else if (settings != null && settings.chineseConvert != .none) {
      novelTitle = _chineseConvert(novelTitle, settings.chineseConvert);
      volumeTitle = _chineseConvert(volumeTitle, settings.chineseConvert);
    }
    return (settings?.customTitle ?? novelTitle, volumeTitle);
  }

  String _getEpubVolumeName(Volume volume, PackSettings settings) {
    var (novelTitle, volumeTitle) = _getEpubVolumeTitle(volume, settings);
    novelTitle = _sanitizeFileName(novelTitle);
    volumeTitle = _sanitizeFileName(volumeTitle);
    return "$novelTitle${Platform.pathSeparator}$volumeTitle.epub";
  }

  void _fillEpubVolume(
    EpubPacker packer,
    Volume volume,
    PackSettings settings,
  ) {
    var novel = volume.catalog.novel;
    var (_, volumeTitle) = _getEpubVolumeTitle(volume, settings);
    packer.docTitle = volumeTitle;
    var (_, originalTitle) = _getEpubVolumeTitle(volume, null);
    packer.originalTitle = settings.customTitle == null ? null : originalTitle;

    packer.creator = _chineseConvert(
      volume.catalog.novel.author,
      settings.chineseConvert,
    );
    packer.source = novel.url;
    packer.publisher = _chineseConvert(
      novel.publisher,
      settings.chineseConvert,
    );
    packer.subjects =
        novel.tags
            ?.map((t) => _chineseConvert(t, settings.chineseConvert))
            .toList() ??
        [];
    packer.description = _chineseConvert(
      novel.description,
      settings.chineseConvert,
    );
    // 当识别出丛书编号时才设置丛书名 否则丛书编号会被当成1
    packer.calibreSeriesIndex = VolumeUtil.getSeriesIndex(volume.volumeName);
    if (packer.calibreSeriesIndex != null) {
      packer.calibreSeries = _chineseConvert(
        volume.catalog.novel.title,
        settings.chineseConvert,
      );
    }
  }

  Future<void> packCombine({
    required LightNovelSource source,
    required Novel novel,
    required List<Volume> volumes,
    required PackSettings settings,
    void Function(CombineVolumeProgress progress)? onProgress,
  }) async {
    onProgress?.call(CombineVolumeProgress(phase: .start));

    EpubPacker packer = EpubPacker(_getEpubCombineName(novel, settings));
    _fillEpubCombine(packer, novel, settings);

    Sequence chapterSeq = Sequence();
    Sequence imageSeq = Sequence();

    Uint8List? coverData = novel.coverUrl == null
        ? null
        : await _downloadImageByUrl(novel.coverUrl!);
    if (coverData != null && coverData.isNotEmpty) {
      String coverId = imageSeq.next.toString().padLeft(6, '0');
      String coverName = "images/$coverId.jpg";
      packer.addImage(name: "OEBPS/$coverName", data: coverData);
      packer.cover = coverName;
    }

    if (settings.addTitle) {
      packer.addStylesheet(styleCss());
    }

    for (Volume volume in volumes) {
      onProgress?.call(
        CombineVolumeProgress(phase: .resolvingVolume, volume: volume),
      );

      NavPoint volumeNavPoint = NavPoint(
        _chineseConvert(volume.volumeName, settings.chineseConvert),
      );
      for (var i = 0; i < volume.chapters.length; i++) {
        var chapter = volume.chapters[i];
        onProgress?.call(
          CombineVolumeProgress(
            phase: .resolvingChapter,
            volume: volume,
            chapter: chapter,
          ),
        );
        var doc = await _resolveChapter(
          chapter: chapter,
          packer: packer,
          imageSeq: imageSeq,
          settings: settings,
        );
        _addTitle(
          doc,
          _chineseConvert(chapter.chapterName, settings.chineseConvert),
        );
        String html = _closeTag(doc);
        html = _appendXmlDeclare(html);
        String chapterId = chapterSeq.next.toString().padLeft(6, "0");
        String name = "chapter$chapterId.xhtml";
        packer.addChapter(
          addNavPoint: false,
          name: "OEBPS/$name",
          title: _chineseConvert(chapter.chapterName, settings.chineseConvert),
          chapterContent: _chineseConvert(html, settings.chineseConvert),
        );
        NavPoint chapterNavPoint = NavPoint(
          _chineseConvert(chapter.chapterName, settings.chineseConvert),
          src: name,
        );
        volumeNavPoint.addChild(chapterNavPoint);
        if (i == 0) {
          volumeNavPoint.src = name;
        }
        onProgress?.call(
          CombineVolumeProgress(
            phase: .resolvedChapter,
            volume: volume,
            chapter: chapter,
          ),
        );
      }
      packer.addNavPoint(volumeNavPoint);
      onProgress?.call(
        CombineVolumeProgress(
          phase: .resolvedVolume,
          volume: volume,
        ),
      );
    }
    packer.pack();
    onProgress?.call(
      CombineVolumeProgress(
        phase: .completed,
        path: packer.absolutePath,
      ),
    );
  }

  String _getEpubCombineName(Novel novel, PackSettings settings) {
    String title = _sanitizeFileName(
      settings.customTitle ??
          _chineseConvert(novel.title, settings.chineseConvert),
    );
    return "$title${Platform.pathSeparator}$title.epub";
  }

  void _fillEpubCombine(EpubPacker packer, Novel novel, PackSettings settings) {
    packer.docTitle =
        settings.customTitle ??
        _chineseConvert(novel.title, settings.chineseConvert);
    packer.originalTitle = settings.customTitle == null ? null : novel.title;
    packer.creator = _chineseConvert(novel.author, settings.chineseConvert);
    packer.source = novel.url;
    packer.publisher = _chineseConvert(
      novel.publisher,
      settings.chineseConvert,
    );
    packer.subjects =
        novel.tags
            ?.map((t) => _chineseConvert(t, settings.chineseConvert))
            .toList() ??
        [];
    packer.description = _chineseConvert(
      novel.description!,
      settings.chineseConvert,
    );
  }

  Future<Document> _resolveChapter({
    required Chapter chapter,
    required EpubPacker packer,
    required PackSettings settings,
    required Sequence imageSeq,
    LightNovelCoverDetector? detector,
  }) async {
    Document doc = await source.getNovelChapter(chapter);
    // 处理图片资源
    await _resolveImages(
      doc: doc,
      packer: packer,
      imageSeq: imageSeq,
      detector: detector,
    );

    // 添加章节标题
    if (settings.addTitle) {
      doc.head!.append(
        Element.html(
          '<link rel="stylesheet" type="text/css" href="styles/style.css">',
        ),
      );
      var firstChild = doc.body!.firstChild;
      Node chapterTitle = Element.html(
        '<div class="chapter-title">${chapter.chapterName}</div>',
      );
      doc.body!.insertBefore(chapterTitle, firstChild);
    }
    return doc;
  }

  Future<void> _resolveImages({
    required Document doc,
    required EpubPacker packer,
    required Sequence imageSeq,
    required LightNovelCoverDetector? detector,
  }) async {
    List<Element> imgList = doc.querySelectorAll("img");
    for (var img in imgList) {
      var imageData = await _downloadImage(img);
      if (imageData == null) {
        continue;
      }
      String imageName = "${imageSeq.next.toString().padLeft(6, '0')}.jpg";
      String relativeSrc = "images/$imageName";
      packer.addImage(name: "OEBPS/$relativeSrc", data: imageData);
      String src = img.attributes["src"]!;
      img.attributes["src"] = relativeSrc;
      try {
        detector?.add("OEBPS/$relativeSrc", imageData);
      } on UnsupportedImageException catch (e) {
        // console.writeLine("$src ${e.message}");
      }
    }
    HTMLUtil.wrapDuoKanImage(doc.body!);
  }

  Future<Uint8List?> _downloadImage(Element img) async {
    String? src = img.attributes["src"];
    if (src == null || src.trim().isEmpty) {
      return null;
    }
    return await _downloadImageByUrl(src);
  }

  Future<Uint8List?> _downloadImageByUrl(String url) async {
    try {
      Uint8List imageData = await source.getImage(url);
      if (imageData.isEmpty) {
        // console.writeLine("$url 图片下载失败: 图片下载为空");
        return null;
      }
      return imageData;
    } catch (e) {
      logger.w("$url 图片下载失败");
      // console.writeLine("$url 图片下载失败: $e");
      return null;
    }
  }

  Future<void> _resolveCover({
    required Volume volume,
    required EpubPacker packer,
    required Sequence imageSeq,
    required LightNovelCoverDetector coverDetector,
  }) async {
    // 优先使用volume.cover 但需检测比例
    if (volume.cover != null) {
      String coverId = imageSeq.next.toString().padLeft(6, '0');
      String coverName = "images/$coverId.jpg";
      Uint8List? coverData = await _downloadImageByUrl(volume.cover!);
      if (coverData != null && coverData.isNotEmpty) {
        packer.addImage(name: "OEBPS/$coverName", data: coverData);
        coverDetector.addFirst("OEBPS/$coverName", coverData);
      }
    }
    String? cover = coverDetector.detectCover();
    if (cover != null) {
      packer.cover = cover.replaceFirst("OEBPS/", "");
    }
  }

  String _sanitizeFileName(String name) {
    var keywords = {":", "*", "?", "\"", "\\", "/", "<", ">", "|", "\\0", "　"};
    for (var keyword in keywords) {
      name = name.replaceAll(keyword, " ");
    }
    if (name.startsWith(".")) {
      name = name.substring(1);
    }
    if (name.endsWith(".")) {
      name = name.substring(0, name.length - 1);
    }
    // 替换连续空格为一个空格
    name = name.replaceAllMapped(RegExp("\\s{2,}"), (_) => " ");
    return name.trim();
  }

  // 添加title元素
  void _addTitle(Document document, String title) {
    var element = document.createElement("title");
    element.text = title;
    document.head?.append(element);
  }

  /// 将标签闭合
  String _closeTag(Document document) {
    String html = document.outerHtml;
    RegExp regExp = RegExp("(<(?:img|link).*?)>");
    Iterable<RegExpMatch> matches = regExp.allMatches(html);
    for (var match in matches) {
      String segment = match.group(0)!;
      if (!segment.endsWith("/>")) {
        String newImg = "${match.group(1)!}/>";
        html = html.replaceAll(segment, newImg);
      }
    }
    return html;
  }

  String _appendXmlDeclare(String html) {
    String xml = '<?xml version="1.0" encoding="utf-8"?>';
    String docType = '<!DOCTYPE html>';
    return '$xml\n$docType\n$html';
  }

  T _chineseConvert<T extends String?>(T html, ChineseConvert cc) {
    if (html == null) {
      return html;
    }
    if (cc == .t2s) {
      return t2s(html) as T;
    } else if (cc == .s2t) {
      return s2t(html) as T;
    }
    return html;
  }
}
