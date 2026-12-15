import 'dart:io';

import 'package:bili_novel_packer/logger.dart';
import 'package:bili_novel_packer/tui/components/packer_app.dart';
import 'package:nocterm/nocterm.dart';

Future<void> main() async {
  final useLinuxTerminalBackend =
      Platform.isLinux &&
      stdin.hasTerminal &&
      stdout.hasTerminal &&
      !File(getShellHandlePath()).existsSync();

  try {
    await runApp(
      TuiTheme(
        data: TuiThemeData.dark,
        child: Navigator(home: PackerApp()),
      ),
      // Linux上退出后输入无回显问题
      backend: useLinuxTerminalBackend ? _LinuxTerminalBackend() : null,
    );
  } catch (e) {
    logger.e(e);
  }
}

class _LinuxTerminalBackend extends StdioBackend {
  (bool, bool)? _inputModes;

  @override
  void enableRawMode() {
    try {
      _inputModes = (stdin.echoMode, stdin.lineMode);
    } on StdinException {
      // Keep Nocterm's default cleanup if the input settings are unavailable.
    }
    super.enableRawMode();
  }

  @override
  void disableRawMode() {
    try {
      // Nocterm 0.9.0 omits this escape sequence during signal-based shutdown.
      writeRaw(EscapeCodes.disable.bracketedPasteMode);
    } finally {
      final modes = _inputModes;
      if (modes == null) {
        super.disableRawMode();
      } else {
        final (echoMode, lineMode) = modes;
        try {
          stdin.lineMode = lineMode;
        } finally {
          stdin.echoMode = echoMode;
        }
      }
    }
  }
}
