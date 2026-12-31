import 'package:bili_novel_packer/util/system_util.dart';
import 'package:test/test.dart';

void main() {
  test('reads a common proxy and a URL', () {
    for (final value in ['localhost:7890', 'http://localhost:7890/']) {
      final config = ProxyConfig.parse(value);
      expect(config.host, 'localhost');
      expect(config.port, 7890);
    }
  });
  test('accepts IPs, DNS names and explicit default ports', () {
    expect(ProxyConfig.parse('127.0.0.1:1').port, 1);
    expect(ProxyConfig.parse('[::1]:65535').host, '::1');
    expect(ProxyConfig.parse('http://example.org:80').port, 80);
    expect(
      ProxyConfig.parse(' HTTPS://Proxy-1.test:443/ ').host,
      'proxy-1.test',
    );
  });
  test('uses default ports when omitted', () {
    expect(ProxyConfig.parse('localhost').port, 80);
    expect(ProxyConfig.parse('https://example.org').port, 443);
  });
  test('prefers HTTPS and falls back to HTTP', () {
    expect(ProxyConfig.parse('http=a:81;https=b:82').host, 'b');
    expect(ProxyConfig.parse('http=a:81;https=b:0').port, 81);
  });
  test('reports overflowing ports and supports fallback', () {
    const invalid = 'proxy:99999999999999999999999999999999999999999999';
    expect(() => ProxyConfig.parse(invalid), throwsFormatException);
    expect(ProxyConfig.tryParse(invalid), isNull);
    expect(ProxyConfig.parse('https=$invalid;http=a:81').port, 81);
  });
  test('rejects missing, unsupported and invalid settings', () {
    for (final value in [
      null,
      '',
      'socks=a:42',
      'socks5://a:42',
      'a:65536',
      'a:bad',
      'a:0',
      'bad host:80',
    ]) {
      expect(
        () => ProxyConfig.parse(value),
        throwsFormatException,
        reason: value,
      );
      expect(ProxyConfig.tryParse(value), isNull, reason: value);
    }
  });
}
