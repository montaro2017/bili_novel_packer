import 'dart:io';

import 'package:bili_novel_packer/interceptor/retry_interceptor.dart';
import 'package:dio/dio.dart';
import 'package:test/test.dart';

void main() {
  for (final recover in [false, true]) {
    test('stalled image response with recovery=$recover', () async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      var attempts = 0;
      server.listen((request) async {
        attempts++;
        final response = request.response..contentLength = 2;
        if (recover && attempts == 2) {
          response.add([1, 2]);
          await response.close();
        } else {
          response.add([1]);
          await response.flush(); // Leave the last byte outstanding.
        }
      });
      final dio = Dio(
        BaseOptions(
          receiveTimeout: const Duration(milliseconds: 150),
          responseType: ResponseType.bytes,
        ),
      );
      addTearDown(() => dio.close(force: true));
      dio.interceptors.add(RetryInterceptor(dio: dio, maxRetries: 1));

      final result = dio.get<List<int>>(
        'http://127.0.0.1:${server.port}/image',
      );
      if (recover) {
        expect((await result).data, [1, 2]);
      } else {
        await expectLater(
          result,
          throwsA(
            isA<DioException>().having(
              (e) => e.type,
              'type',
              DioExceptionType.receiveTimeout,
            ),
          ),
        );
      }
      expect(attempts, 2);
    });
  }
}
