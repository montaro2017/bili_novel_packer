import 'dart:async';
import 'dart:typed_data';

import 'package:bili_novel_packer/interceptor/logging_interceptor.dart';
import 'package:bili_novel_packer/interceptor/rate_limit_interceptor.dart';
import 'package:bili_novel_packer/interceptor/retry_interceptor.dart';
import 'package:bili_novel_packer/light_novel/base/light_novel_model.dart';
import 'package:bili_novel_packer/light_novel/base/light_novel_source.dart';
import 'package:bili_novel_packer/light_novel/wenku_novel/wenku_novel.dart';
import 'package:bili_novel_packer/logger.dart';
import 'package:bili_novel_packer/util/html_util.dart';
import 'package:bili_novel_packer/util/url_util.dart';
import 'package:dio/dio.dart';
import 'package:gbk_codec/gbk_codec.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart';
import 'package:synchronized/synchronized.dart';

class WenkuNovelSource implements LightNovelSource {
  static final RegExp _exp1 = RegExp("wenku8.net/book/(\\d+)");
  static final RegExp _exp2 = RegExp("wenku8.net/novel/\\d+/(\\d+)/");
  static final String domain = "https://www.wenku8.net";

  static final String userAgent =
      "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/118.0.0.0 Safari/537.36";

  static final Lock lock = Lock();

  late final Dio _dio;

  WenkuNovelSource() {
    FutureOr<String?> gbkDecoder(responseBytes, options, responseBody) {
      return gbk_bytes.decode(responseBytes);
    }

    var headers = {
      "User-Agent": userAgent,
      "Accept-Encoding": [],
      "Sec-Fetch-Dest": "document",
      "Sec-Fetch-Mode": "navigate",
      "Sec-Fetch-Site": "none",
    };
    var options = BaseOptions(
      baseUrl: domain,
      headers: headers,
      responseType: ResponseType.plain,
      responseDecoder: gbkDecoder,
      validateStatus: (status) {
        if (status == null) return false;
        return status >= 200 && status < 400;
      },
    );
    _dio = Dio(options);
    _dio.interceptors.add(RateLimitInterceptor(20, Duration(minutes: 1)));
    _dio.interceptors.add(
      RetryInterceptor(dio: _dio, delay: Duration(seconds: 3)),
    );
    _dio.interceptors.add(LoggingInterceptor(printer: logger.i));
  }

  @override
  final String name = "轻小说文库";
  @override
  final String sourceUrl = "https://www.wenku8.net/login.php";

  @override
  Future<Novel> getNovel(String url) async {
    String id = _getId(url);
    WenkuNovel novel = WenkuNovel();
    url = "$domain/book/$id.htm";
    novel.url = url;
    var html = (await _dio.get(url)).toString();
    var doc = parse(html);
    try {
      novel.id = id.toString();
      var docTitle = doc
          .querySelector("#content")!
          .querySelector("table:nth-child(1)")!
          .querySelector("span b")!
          .text;
      var (title, alias) = _parseTitle(docTitle);
      novel
        ..title = title
        ..alias = alias;
      novel.coverUrl = doc
          .querySelector("#content table img")!
          .attributes["src"]!;
      List<Element> details = doc
          .querySelector("#content table:nth-child(1)")!
          .querySelector("tr:nth-child(2)")!
          .querySelectorAll("td");
      novel.status = details[2].text.replaceFirst("文章状态：", "");
      novel.author = details[1].text.replaceFirst("小说作者：", "");

      Element td = doc
          .querySelectorAll("#content table")[2]
          .querySelectorAll("td")[1];

      novel.tags = td
          .querySelector("span")!
          .text
          .replaceFirst("作品Tags：", "")
          .split(" ");
      novel.description = td.querySelectorAll("span").last.text;

      novel.catalogUrl = doc
          .querySelector("legend + div > a")!
          .attributes["href"]!;
      if (!novel.catalogUrl.startsWith("http")) {
        novel.catalogUrl =
            domain +
            (novel.catalogUrl.startsWith("/") ? "" : "/") +
            novel.catalogUrl;
      }
      return novel;
    } catch (e) {
      logger.e(e);
      logger.i(html);
      rethrow;
    }
  }

  (String, String?) _parseTitle(String docTitle) {
    if (!docTitle.contains("(") || !docTitle.contains(")")) {
      return (docTitle, null);
    }
    var start = docTitle.indexOf("(");
    var end = docTitle.indexOf(")", start);
    var title = docTitle.substring(0, start);
    var alias = docTitle.substring(start + 1, end);
    return (title, alias);
  }

  @override
  Future<Catalog> getNovelCatalog(Novel novel) async {
    String url = (novel as WenkuNovel).catalogUrl;
    String prefix = URLUtil.resolve(url, "./");
    var html = (await _dio.get(url)).toString();
    var doc = parse(html);
    var tdList = doc.querySelectorAll("table td");
    var catalog = Catalog(novel);
    Volume? volume;
    for (var td in tdList) {
      var styleClass = td.attributes["class"];
      if (styleClass == "vcss") {
        if (volume != null) {
          catalog.volumes.add(volume);
        }
        volume = Volume(td.text, catalog);
      } else if (styleClass == "ccss") {
        var link = td.querySelector("a");
        if (link == null) continue;
        var href = link.attributes["href"];
        if (volume == null) continue;
        var chapter = Chapter(
          link.text,
          "$prefix/$href",
          volume,
        );
        // 将插图移动至最前面
        if (chapter.chapterName == "插图") {
          volume.chapters.insert(0, chapter);
        } else {
          volume.chapters.add(chapter);
        }
      }
    }
    if (volume != null) {
      catalog.volumes.add(volume);
    }
    return catalog;
  }

  @override
  Future<Document> getNovelChapter(Chapter chapter) async {
    return _getNovelChapter(chapter);
  }

  Future<Document> _getNovelChapter(Chapter chapter) async {
    String url = chapter.chapterUrl!;
    logger.i("${chapter.chapterName} ${chapter.chapterUrl}");
    var html = (await _dio.get(url)).toString();
    var doc = parse(html);
    var outerHtml = doc.outerHtml;
    if (outerHtml.contains("Cloudflare") && outerHtml.contains("Ray ID")) {
      throw Exception("Cloudflare Error");
    }
    var content = doc.querySelector("#content");
    if (content == null) {
      logger.i(html);
      throw "运行出错，请提交Issues并上传日志文件($logFilePath)，下次运行会清空日志。";
    }
    HTMLUtil.removeElements(content.querySelectorAll("#contentdp"));
    HTMLUtil.removeElements(content.querySelectorAll("br"));
    return _wrapDocument(content);
  }

  @override
  (bool, String?) supportUrl(String url) {
    return (_exp1.hasMatch(url) || _exp2.hasMatch(url), null);
  }

  String _getId(String url) {
    var match = _exp1.firstMatch(url);
    if (match != null && match.groupCount > 0) {
      return match.group(1)!;
    }
    match = _exp2.firstMatch(url);
    if (match != null && match.groupCount > 0) {
      return match.group(1)!;
    }
    throw "Unsupported url: $url";
  }

  Document _wrapDocument(Element content) {
    Document doc = Document.html(LightNovelSource.html);
    var nodes = content.nodes;
    for (var node in nodes) {
      if (node is Text) {
        String text = node.data.trim();
        if (text.isEmpty) continue;
        var element = Element.tag("p")..text = text;
        doc.body!.append(element);
      } else {
        doc.body!.append(node.clone(true));
      }
    }
    var links = doc.querySelectorAll("a");
    for (var link in links) {
      HTMLUtil.unwrap(link);
    }
    return doc;
  }

  @override
  Future<Uint8List> getImage(String url) {
    return _dio
        .get(url, options: Options(responseType: ResponseType.bytes))
        .then((res) {
          return res.data as Uint8List;
        });
  }
}
