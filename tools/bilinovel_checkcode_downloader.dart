import 'dart:io';

import 'package:bili_novel_packer/interceptor/logging_interceptor.dart';
import 'package:bili_novel_packer/interceptor/rate_limit_interceptor.dart';
import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:html/parser.dart';

const _dataDirectory = 'tools/bilinovel-checkcodes';
final baseUrl = "https://www.bilinovel.net";
const userAgent =
    "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36";

void main() async {
  int size = 100;
  var option = _createBaseOptions(baseUrl);
  var dio = _createTextDio(option);

  String url = "https://www.bilinovel.net/search.html";
  for (var i = 99; i <= size;) {
    var html = (await dio.post(
      url,
      data: {"searchkey": "圣女"},
      options: Options(contentType: Headers.formUrlEncodedContentType),
    )).toString();
    var doc = parse(html);
    var img = doc.querySelector("img#search-captcha");
    if (img != null) {
      var src = img.attributes["src"]!;
      var absSrc = "https://www.bilinovel.net$src";
      var bytes = (await dio.get(
        absSrc,
        options: Options(responseType: ResponseType.bytes),
      )).data;

      String name = "${i.toString().padLeft(3, '0')}.png";
      var file = File(_dataDirectory + Platform.pathSeparator + name);
      file.writeAsBytes(bytes);
      i++;
    }
  }
}

BaseOptions _createBaseOptions(String baseUrl) {
  baseUrl = baseUrl.startsWith("http") ? baseUrl : "https://$baseUrl";
  return BaseOptions(
    baseUrl: baseUrl,
    connectTimeout: const Duration(seconds: 15),
    receiveTimeout: const Duration(seconds: 30),
    headers: {
      "Accept": "*/*",
      "Accept-Language": "zh-CN,zh;q=0.9",
      "Cookie": "night=0",
      "Referer": baseUrl,
      "User-Agent": userAgent,
    },
    responseType: ResponseType.plain,
    validateStatus: (status) {
      if (status == null) return false;
      return status >= 200 && status < 400;
    },
  );
}

Dio _createTextDio(BaseOptions options) {
  final textRateLimitInterceptor = RateLimitInterceptor(
    15,
    Duration(minutes: 1),
  );

  var dio = Dio(options);
  dio.interceptors.add(textRateLimitInterceptor);
  final cookieJar = CookieJar();
  dio.interceptors.add(CookieManager(cookieJar));
  dio.interceptors.add(LoggingInterceptor(printer: print, level: .header));
  return dio;
}
