import 'package:bili_novel_packer/light_novel/bili_novel/bili_novel_captcha_recognizer.dart';
import 'package:dio/dio.dart';
import 'package:html/dom.dart';
import 'package:html/parser.dart';

class BiliNovelCheckCodeInterceptor extends Interceptor {
  final Dio dio;
  final BiliNovelCaptchaRecognizer recognizer = BiliNovelCaptchaRecognizer();

  BiliNovelCheckCodeInterceptor({required this.dio});

  @override
  void onResponse(Response response, ResponseInterceptorHandler handler) async {
    if (response.data is! String) {
      handler.next(response);
      return;
    }
    var html = response.toString();
    var doc = parse(html, sourceUrl: response.realUri.toString());
    if (!isCheckCode(doc)) {
      handler.next(response);
      return;
    }
    try {
      var resp = await passCheckCode(doc, response);
      handler.next(resp);
    } on DioException catch (e) {
      handler.reject(e);
    } catch (e, stackTrace) {
      handler.reject(
        DioException(
          requestOptions: response.requestOptions,
          stackTrace: stackTrace,
          error: e,
        ),
      );
    }
  }

  bool isCheckCode(Document doc) {
    var title = doc.querySelector("title")?.text ?? "";
    var form = doc.querySelector("form");
    var img = doc.querySelector("img#search-captcha");
    return title.contains("验证") && form != null && img != null;
  }

  Future<Response<dynamic>> passCheckCode(
    Document doc,
    Response response,
  ) async {
    var requestOptions = response.requestOptions;
    var form = doc.querySelector("form")!;
    var inputs = form.querySelectorAll("input");
    var fields = Map<String, String>.fromEntries(
      inputs
          .where(
            (input) =>
                input.attributes["name"] != null &&
                input.attributes["value"] != null,
          )
          .map(
            (input) =>
                MapEntry(input.attributes["name"]!, input.attributes["value"]!),
          ),
    );
    var src = doc.querySelector("img#search-captcha")!.attributes["src"]!;
    var absUrl = response.realUri.resolve(src).toString();
    var bytes = (await dio.get(
      absUrl,
      options: Options(responseType: ResponseType.bytes),
    )).data;
    final recognition = recognizer.recognizePng(bytes);
    if (!recognition.isComplete) {
      throw const FormatException('Unable to recognize the captcha image.');
    }
    fields["search_code"] = recognition.code;

    var resp = await dio.post(
      response.realUri.toString(),
      data: fields,
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    if (resp.statusCode == 303) {
      return dio.fetch(requestOptions);
    }
    return Future.value(resp);
  }
}
