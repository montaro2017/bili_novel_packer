import 'dart:convert';
import 'dart:io';

import 'package:bili_novel_packer/logger.dart';

class ProxyConfig {
  const ProxyConfig(this.host, this.port);

  final String host;
  final int port;

  static ProxyConfig? parse(String? value) {
    if (value == null) return null;
    final entries = <String, String>{};
    for (final item in value.split(';')) {
      final match = RegExp(r'^(\w+)=(.*)$').firstMatch(item.trim());
      if (match == null) {
        if (item.trim().isNotEmpty) entries['default'] = item.trim();
      } else {
        entries[match[1]!.toLowerCase()] = match[2]!.trim();
      }
    }
    for (final key in ['https', 'http', 'default']) {
      final address = entries[key];
      if (address == null) continue;
      final uri = Uri.tryParse(
        address.contains('://') ? address : 'http://$address',
      );
      if (uri == null ||
          !['http', 'https'].contains(uri.scheme) ||
          uri.host.isEmpty ||
          uri.host.contains('%20') ||
          uri.port < 1 ||
          uri.port > 65535) {
        continue;
      }
      return ProxyConfig(uri.host, uri.port);
    }
    return null;
  }
}

/// 读取手动代理地址，优先使用 HTTPS 目标对应的配置。不执行 PAC。
Future<ProxyConfig?> getSystemProxy() async {
  if (Platform.isWindows) {
    final settings = await _runChecked('reg.exe', [
      'query',
      r'HKCU\Software\Microsoft\Windows\CurrentVersion\Internet Settings',
    ]);
    if (settings == null) return null;
    if (!RegExp(r'ProxyEnable\s+REG_DWORD\s+0x1\s').hasMatch(settings)) {
      return null;
    }
    return ProxyConfig.parse(
      RegExp(
        r'ProxyServer\s+REG_SZ\s+([^\r\n]+)',
      ).firstMatch(settings)?.group(1),
    );
  }
  if (Platform.isMacOS) {
    final settings = await _runChecked('/usr/sbin/scutil', ['--proxy']);
    if (settings == null) return null;
    final fields = {
      for (final line in const LineSplitter().convert(settings))
        if (line.contains(' : '))
          line.split(' : ').first.trim(): line.split(' : ').last.trim(),
    };
    for (final scheme in ['HTTPS', 'HTTP']) {
      final host = fields['${scheme}Proxy'];
      final port = fields['${scheme}Port'];
      if (fields['${scheme}Enable'] == '1' && host != null && port != null) {
        final proxy = ProxyConfig.parse('$host:$port');
        if (proxy != null) return proxy;
      }
    }
  }
  if (Platform.isLinux) {
    const schema = 'org.gnome.system.proxy';
    Future<String?> read(String group, String key) async => (await _runChecked(
      'gsettings',
      ['get', group, key],
    ))?.trim().replaceAll("'", '');
    if (await read(schema, 'mode') == 'manual') {
      for (final scheme in ['https', 'http']) {
        final host = await read('$schema.$scheme', 'host');
        if (host == null || host.isEmpty) continue;
        final port = await read('$schema.$scheme', 'port');
        if (port == null) continue;
        final proxy = ProxyConfig.parse('$host:$port');
        if (proxy != null) return proxy;
      }
    }
    for (final key in [
      'https_proxy',
      'HTTPS_PROXY',
      'http_proxy',
      'HTTP_PROXY',
    ]) {
      final proxy = ProxyConfig.parse(Platform.environment[key]);
      if (proxy != null) return proxy;
    }
  }
  return null;
}

Future<void> revealFile(String path) async {
  try {
    final file = File(path).absolute;
    if (Platform.isWindows) {
      await _runChecked('explorer.exe', [
        '/select,',
        file.path,
      ]);
      return;
    }
    if (Platform.isMacOS) {
      await _runChecked('/usr/bin/open', ['-R', file.path]);
      return;
    }
    if (Platform.isLinux) {
      final result = await _runChecked('gdbus', [
        'call',
        '--session',
        '--dest',
        'org.freedesktop.FileManager1',
        '--object-path',
        '/org/freedesktop/FileManager1',
        '--method',
        'org.freedesktop.FileManager1.ShowItems',
        jsonEncode([file.uri.toString()]),
        "''",
      ]);
      if (result == null) {
        await _runChecked('xdg-open', [file.parent.path]);
        return;
      }
    }
  } catch (e) {
    logger.e(e);
  }
}

/// 成功时返回标准输出（可能为空），默认在命令失败时返回 null。
Future<String?> _runChecked(
  String executable,
  List<String> arguments, {
  bool checkExitCode = false,
}) async {
  late final ProcessResult result;
  try {
    result = await Process.run(executable, arguments);
  } on ProcessException {
    if (checkExitCode) rethrow;
    return null;
  }
  if (result.exitCode != 0) {
    if (!checkExitCode) return null;
    throw ProcessException(
      executable,
      arguments,
      result.stderr.toString(),
      result.exitCode,
    );
  }
  return result.stdout as String;
}
