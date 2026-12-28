import 'package:bili_novel_packer/util/system_util.dart';
import 'package:test/test.dart';

void main() {
  test('reads a common proxy and a URL', () {
    for (final value in ['localhost:7890', 'http://localhost:7890/']) {
      final config = ProxyConfig.parse(value)!;
      expect(config.host, 'localhost');
      expect(config.port, 7890);
    }
  });
  test('prefers HTTPS and falls back to HTTP', () {
    expect(ProxyConfig.parse('http=a:81;https=b:82')?.host, 'b');
    expect(ProxyConfig.parse('http=a:81;https=b:0')?.port, 81);
  });
  test('rejects missing, unsupported and invalid settings', () {
    for (final value in [
      null,
      '',
      'socks=a:42',
      'socks5://a:42',
      'a:65536',
      'a:bad',
    ]) {
      expect(ProxyConfig.parse(value), isNull);
    }
  });
}
