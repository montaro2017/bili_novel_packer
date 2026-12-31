import 'package:bili_novel_packer/tui/components/clickable.dart';
import 'package:bili_novel_packer/tui/components/packer_app.dart';
import 'package:bili_novel_packer/tui/overlays/proxy_settings_overlay.dart';
import 'package:bili_novel_packer/util/system_util.dart';
import 'package:nocterm/nocterm.dart';
import 'package:test/test.dart';

class _Harness extends StatefulComponent {
  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  final List<OverlayEntry> overlays = [];
  final TextEditingController textController = TextEditingController();
  bool focused = true;
  ProxyType proxyType = .system;
  ProxyConfig? proxyConfig;
  int targetTaps = 0;

  @override
  Component build(BuildContext context) {
    return Column(
      crossAxisAlignment: .start,
      children: [
        Expanded(
          child: TextField(
            controller: textController,
            focused: focused,
            onKeyEvent: (event) {
              if (event.modifiers.ctrl && event.logicalKey == LogicalKey.keyP) {
                _openProxy();
                return true;
              }
              return false;
            },
          ),
        ),
        Clickable(
          onClick: () => _openProxy(),
          builder: (_) => Text('PROXY ${proxyType.label}'),
        ),
        Clickable(
          onClick: () => setState(() => targetTaps++),
          builder: (_) => Text('TARGET $targetTaps'),
        ),
      ],
    );
  }

  void _openProxy() {
    if (overlays.isEmpty) {
      setState(() => focused = false);
    }
    final entry = OverlayEntry(
      opaque: true,
      maintainState: true,
      builder: (_) => ProxySettingsOverlay(
        proxyType: proxyType,
        proxyConfig: proxyConfig,
        onCancel: _pop,
        onConfirm: (type, config) {
          setState(() {
            proxyType = type;
            proxyConfig = config;
          });
          _pop();
        },
      ),
    );
    overlays.add(entry);
    Overlay.of(context).insert(entry);
  }

  void _pop() {
    if (overlays.isEmpty) return;
    final entry = overlays.removeLast();
    entry.remove();
    if (overlays.isEmpty) {
      setState(() => focused = true);
    }
  }
}

void main() {
  // Nocterm 0.9.0 can keep stale MouseRegion callbacks after an overlay is
  // unmounted. Reproduce the custom-proxy submit path that used to break
  // mouse handling after the overlay closed.
  test(
    'mouse remains usable after closing proxy overlay from submit',
    () async {
      await testNocterm('proxy overlay mouse', (tester) async {
        await tester.pumpComponent(Navigator(home: _Harness()));
        await tester.pump(const Duration(milliseconds: 20));
        final state = tester.findState<_HarnessState>();

        await tester.sendKeyEvent(
          KeyboardEvent(
            logicalKey: LogicalKey.keyP,
            modifiers: const ModifierKeys(ctrl: true),
          ),
        );
        await tester.pump(const Duration(milliseconds: 20));
        expect(state.overlays.length, 1);

        await tester.tap(30, 11);
        await tester.pump(const Duration(milliseconds: 20));
        int helpRow() => tester.terminalState
            .getText()
            .split('\n')
            .indexWhere((line) => line.contains('Enter:'));
        final initialRow = helpRow();
        expect(initialRow, greaterThanOrEqualTo(0));

        await tester.pump();
        await tester.sendEnter();
        await tester.pump();
        expect(state.overlays.length, 1);
        expect(tester.terminalState, containsText('代理地址不能为空'));
        expect(helpRow(), initialRow);

        await tester.enterText('127.0.0.1:7890');
        await tester.pump();
        expect(tester.terminalState, isNot(containsText('代理地址不能为空')));
        expect(helpRow(), initialRow);
        await tester.sendEnter();
        await tester.pump(const Duration(milliseconds: 20));
        await tester.pump(const Duration(milliseconds: 100));
        expect(state.overlays.length, 0);
        expect(state.proxyConfig?.host, '127.0.0.1');
        expect(state.proxyConfig?.port, 7890);

        // In the 80x24 harness, PROXY is row 22 and TARGET is row 23.
        await tester.tap(1, 23);
        await tester.pump(const Duration(milliseconds: 20));
        expect(state.targetTaps, 1);

        await tester.tap(1, 22);
        await tester.pump(const Duration(milliseconds: 20));
        expect(state.overlays.length, 1);
      });
    },
  );
}
