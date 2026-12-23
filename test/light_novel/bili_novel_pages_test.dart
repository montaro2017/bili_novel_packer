import 'package:bili_novel_packer/light_novel/base/light_novel_model.dart';
import 'package:bili_novel_packer/light_novel/bili_novel/bili_novel_source.dart';
import 'package:dio/dio.dart';
import 'package:test/test.dart';

void main() {
  const path = '/novel/2848/157617';
  late Map<String, String> files;
  late BiliNovelSource source;
  late Chapter chapter;

  setUp(() {
    files = {};
    final dio = Dio(BaseOptions(baseUrl: BiliNovelSource.baseUrl));
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (request, handler) {
          final body = files[request.uri.path];
          if (body == null) {
            throw StateError('Unexpected request: ${request.uri}');
          }
          handler.resolve(
            Response(requestOptions: request, data: body, statusCode: 200),
          );
        },
      ),
    );
    source = BiliNovelSource(textDio: dio);
    chapter = Chapter(
      '五章',
      '${BiliNovelSource.baseUrl}$path.html',
      Volume('3', Catalog(Novel())),
    );
  });

  String page(
    String body, {
    int number = 1,
    String title = '五章',
    String next = '/novel/2848/157618.html',
    String link = '六章',
  }) =>
      """<script>var ReadParams={url_previous:'/novel/2848/157616.html',url_next:'$next',chapterid:'157617',page:'$number'}</script>
      <h1 id="atitle">$title</h1>
      <div id="acontent">$body</div>
      <div id="footlink"><a class="nextlink">$link</a></div>""";

  test(
    'restores paragraphs after the fixed prefix with a renamed reader script',
    () async {
      final paragraphs = [
        ...List.generate(20, (i) => i + 1),
        25,
        22,
        21,
        24,
        23,
      ];
      final body = paragraphs.map((n) => '<p>$n</p>').join();
      files['$path.html'] =
          '${page(body)}'
          '<script src="/themes/zhmb/js/readtools.js"></script>'
          '<script src="/themes/zhmb/js/other.js"></script>'
          '<script src="/scripts/json2.js"></script>'
          '<script src="/themes/zhmb/js/0k7t7iag.js"></script>';
      files['/themes/zhmb/js/other.js'] = 'var other = 1;';
      files['/themes/zhmb/js/0k7t7iag.js'] = '''
      var seed = Number(chapterId) * 872 + 255;
      if (length > 20) { seed = (seed * 9302 + 49397) % 233280; }
    ''';
      final doc = await source.getNovelChapter(chapter);
      expect(
        doc.querySelectorAll('p').map((p) => int.parse(p.text)),
        List.generate(25, (i) => i + 1),
      );
    },
  );

  test(
    'reads a same-chapter continuation despite a changed button label',
    () async {
      files['$path.html'] = page(
        '<p>开头</p>',
        next: '${path}_2.html',
        link: ' 下一頁 › ',
      );
      files['${path}_2.html'] = page('<p>末段</p>', number: 2, title: '五章（2/2）');
      final doc = await source.getNovelChapter(chapter);
      expect(doc.body!.text, '开头末段');
    },
  );

  test('rejects a jump to page 3 before appending it', () async {
    files['$path.html'] = page(
      '<p>开头</p>',
      next: '${path}_3.html',
      link: '下一页',
    );
    files['${path}_3.html'] = page('<p>末段</p>', number: 3);
    await expectLater(source.getNovelChapter(chapter), throwsFormatException);
  });

  test('rejects a truncated page returned with status 200', () async {
    files['$path.html'] = page('<p>开头……（內容加載失敗！請刷新或更換瀏覽器）</p>');
    await expectLater(source.getNovelChapter(chapter), throwsFormatException);
  });

  test(
    'rejects a premature chapter boundary reported by the page title',
    () async {
      files['$path.html'] = page('<p>开头</p>', title: '五章（1/4）');
      await expectLater(source.getNovelChapter(chapter), throwsFormatException);
    },
  );

  test('rejects a response belonging to another page', () async {
    files['$path.html'] = page('<p>旧页</p>', number: 2);
    await expectLater(source.getNovelChapter(chapter), throwsFormatException);
  });

  test('does not silently end when a next-page URL is missing', () async {
    files['$path.html'] = page('<p>开头</p>', next: '', link: '下一页');
    await expectLater(source.getNovelChapter(chapter), throwsFormatException);
  });

  test(
    'supports a bcontent page with a missing footer and formatted ReadParams',
    () async {
      files['$path.html'] = """
      <script>var ReadParams = {"chapterid": "157617", "url_next": "157617_2.html", "page": "1"};</script>
      <div class="bcontent"><p>第一页</p></div>""";
      files['${path}_2.html'] = page('<p>第二页</p>', number: 2, title: '五章（2/2）');
      final doc = await source.getNovelChapter(chapter);
      expect(doc.body!.text, '第一页第二页');
    },
  );

  test(
    'rejects an invalid continuation instead of treating it as a chapter',
    () async {
      files['$path.html'] = page(
        '<p>开头</p>',
        next: '/novel/2848/157617_foo.html',
        link: '继续',
      );
      await expectLater(source.getNovelChapter(chapter), throwsFormatException);
    },
  );

  test(
    'rejects a reader page when the sorting script has disappeared',
    () async {
      files['$path.html'] =
          '${page("<p>开头</p>")}'
          '<script src="/themes/zhmb/js/readtools.js"></script>';
      await expectLater(source.getNovelChapter(chapter), throwsFormatException);
    },
  );

  test('accepts the last page linking back to the catalog', () async {
    files['$path.html'] = page(
      '<p>完</p>',
      next: '/novel/2848/catalog',
      link: '返回目錄',
    );
    expect((await source.getNovelChapter(chapter)).body!.text, '完');
  });
}
