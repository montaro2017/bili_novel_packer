import 'package:bili_novel_packer/tui/components/marquee.dart';
import 'package:nocterm/nocterm.dart';
import 'package:test/test.dart';

void main() {
  test(
    'late and re-enabled marquees follow the shared scroll position',
    () async {
      await testNocterm('marquee sync', (tester) async {
        Component rows({bool? second}) => Column(
          children: [
            Marquee(speed: 10, child: const Text('abcdefghijklmnopqrstuvwxyz')),
            if (second != null)
              Marquee(
                speed: 10,
                marquee: second,
                child: const Text('abcdefghijklmnopqrstuvwxyz'),
              ),
          ],
        );
        List<String> lines() =>
            tester.terminalState.getText().trim().split('\n');
        final mode = _Mode();
        await tester.pumpComponent(
          ListenableBuilder(
            listenable: mode,
            builder: (_, _) => switch (mode.value) {
              0 => const SizedBox(),
              1 => rows(),
              _ => rows(second: mode.value == 2),
            },
          ),
        );
        Future<void> show(int value) async {
          mode.value = value;
          mode.listener?.call();
          await tester.pump();
        }

        await Future<void>.delayed(const Duration(milliseconds: 350));
        await tester.pump();
        expect(lines().first, isNot('abcd'));
        await show(2);
        expect(lines(), [lines().first, lines().first]);
        await show(3);
        expect(lines().last, 'abcd');
        await show(2);
        expect(lines(), [lines().first, lines().first]);
        await show(0);
        await show(1);
        expect(lines().first, 'abcd');
        await show(0);
      }, size: const Size(4, 2));
    },
  );
}

class _Mode extends Listenable {
  int value = 1;
  VoidCallback? listener;
  @override
  void addListener(VoidCallback callback) => listener = callback;
  @override
  void removeListener(VoidCallback callback) => listener = null;
}
