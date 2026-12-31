import 'dart:async';
import 'dart:io';

import 'package:bili_novel_packer/light_novel/base/light_novel_model.dart';
import 'package:bili_novel_packer/light_novel/bili_novel/bili_novel.dart';
import 'package:bili_novel_packer/pack_settings.dart';
import 'package:bili_novel_packer/tui/components/clickable.dart';
import 'package:bili_novel_packer/tui/components/novel_item.dart';
import 'package:bili_novel_packer/const.dart';
import 'package:bili_novel_packer/light_novel/base/light_novel_source.dart';
import 'package:bili_novel_packer/tui/components/wrap.dart';
import 'package:bili_novel_packer/tui/overlays/pack_settings_overlay.dart';
import 'package:bili_novel_packer/tui/overlays/proxy_settings_overlay.dart';
import 'package:bili_novel_packer/tui/overlays/select_chapter_overlay.dart';
import 'package:bili_novel_packer/tui/pack_controller.dart';
import 'package:bili_novel_packer/util/system_util.dart';
import 'package:nocterm/nocterm.dart';

class PackerApp extends StatefulComponent {
  @override
  State<StatefulComponent> createState() => _PackerAppState();
}

class _PackerAppState extends State<PackerApp> {
  dynamic errMsg;
  bool focused = true;
  WorkMode mode = .manual;
  ProxyType proxyType = .system;
  ProxyConfig? _proxyConfig;

  final List<OverlayEntry> _overlays = [];
  final ScrollController scrollController = AutoScrollController();
  final TextEditingController textController = TextEditingController();
  late PackController packController = PackController(
    resolver: (novel, catalog) async {
      if (mode == .manual) {
        return _resolveManualSettings(catalog);
      }
      return _defaultSettings(catalog);
    },
  );

  ProxyConfig? get proxyConfig => _proxyConfig;

  set proxyConfig(ProxyConfig? config) {
    _proxyConfig = config;
  }

  int get numberOfQueues => packController.queueSize;

  WorkStatus get status {
    return packController.running ? .working : .idle;
  }

  @override
  void dispose() {
    textController.dispose();
    scrollController.dispose();
    packController.dispose();
  }

  @override
  void initState() {
    super.initState();

    // 初始化代理
    if (proxyType == .system) {
      getSystemProxy().then(
        (config) => {
          setState(() => proxyConfig = config),
        },
      );
    }

    packController.addListener(() {
      SchedulerBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        scrollController.scrollToEnd();
      });
    });

    // Windows Terminal v1.25.3133.0
    if (Platform.isWindows) {
      var terminal = TerminalBinding.instance.terminal;
      terminal
        ..write(EscapeCodes.disable.kittyKeyboard)
        ..flush();
    }
  }

  @override
  Component build(BuildContext context) {
    return Column(
      mainAxisAlignment: .start,
      crossAxisAlignment: .stretch,
      children: [
        _title(),
        Expanded(
          child: ListenableBuilder(
            listenable: packController,
            builder: (context, _) => _wrapper(),
          ),
        ),
        _input(),
      ],
    );
  }

  Component _title() {
    var theme = TuiTheme.of(context);
    return Padding(
      padding: EdgeInsets.all(1),
      child: Row(
        children: [
          Text("📚 Bili Novel Packer "),
          Text(
            "($version)",
            style: TextStyle(color: theme.outlineVariant),
          ),
        ],
      ),
    );
  }

  Component _wrapper() {
    var progresses = packController.visibleProgresses;
    if (progresses.isEmpty) {
      return Expanded(child: Container());
    }
    return Expanded(
      child: Padding(
        padding: EdgeInsets.only(left: 4, bottom: 1),
        child: ListView.separated(
          controller: scrollController,
          itemCount: progresses.length,
          itemBuilder: (context, index) {
            return Expanded(child: NovelItem(progress: progresses[index]));
          },
          separatorBuilder: (context, index) {
            return SizedBox(height: 1);
          },
        ),
      ),
    );
  }

  Component _input() {
    var theme = TuiTheme.of(context);
    return Column(
      crossAxisAlignment: .start,
      children: [
        Divider(),
        Row(
          children: [
            Text("› "),
            Expanded(
              child: TextField(
                controller: textController,
                focused: focused,
                onKeyEvent: _onKeyEvent,
                onSubmitted: _onSubmitted,
                onChanged: (_) {
                  setState(() {
                    errMsg = null;
                  });
                },
              ),
            ),
          ],
        ),
        Divider(),
        Padding(
          padding: EdgeInsets.only(left: 3),
          child: Text(
            errMsg ?? "",
            style: TextStyle(color: theme.error),
          ),
        ),
        // 状态栏
        Padding(
          padding: EdgeInsets.only(left: 3),
          child: Wrap(
            spacing: Text(
              " · ",
              style: TextStyle(
                color: theme.outlineVariant,
              ),
            ),
            children: [
              ListenableBuilder(
                listenable: packController,
                builder: (_, _) => RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(text: status.label),
                      TextSpan(
                        text: "($numberOfQueues 在队列)",
                        style: TextStyle(color: theme.outlineVariant),
                      ),
                    ],
                  ),
                ),
              ),

              Clickable(
                onClick: () {
                  _toggleWorkMode();
                },
                builder: (hover) => RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text: "Tab: ",
                        style: TextStyle(
                          color: hover ? null : theme.outlineVariant,
                          decoration: hover ? TextDecoration.underline : null,
                        ),
                      ),
                      TextSpan(
                        text: mode.label,
                        style: TextStyle(
                          decoration: hover ? TextDecoration.underline : null,
                        ),
                      ),
                      // TextSpan(
                      //   text: "(${mode.desc})",
                      //   style: TextStyle(
                      //     color: theme.outlineVariant,
                      //   ),
                      // ),
                    ],
                  ),
                ),
              ),

              Clickable(
                onClick: () {
                  _showProxySettingsOverlay();
                },
                builder: (hover) => RichText(
                  text: TextSpan(
                    children: [
                      TextSpan(
                        text: "Ctrl + P: ",
                        style: TextStyle(
                          color: hover ? null : theme.outlineVariant,
                          decoration: hover ? TextDecoration.underline : null,
                        ),
                      ),
                      TextSpan(
                        text: proxyType.label,
                        style: TextStyle(
                          decoration: hover ? TextDecoration.underline : null,
                        ),
                      ),
                      if (proxyType != .none)
                        TextSpan(
                          children: [
                            TextSpan(text: "("),
                            if (proxyConfig == null)
                              TextSpan(text: "无")
                            else
                              TextSpan(
                                text:
                                    "${proxyConfig!.host}:${proxyConfig!.port}",
                              ),
                            TextSpan(text: ")"),
                          ],
                          style: TextStyle(color: theme.outlineVariant),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  bool _onKeyEvent(KeyboardEvent event) {
    if (event.logicalKey == LogicalKey.tab) {
      _toggleWorkMode();
      return true;
    }
    if (event.logicalKey == LogicalKey.arrowUp) {
      scrollController.scrollUp();
      return true;
    }
    if (event.logicalKey == LogicalKey.arrowDown) {
      scrollController.scrollDown();
      return true;
    }
    if (event.logicalKey == LogicalKey.pageUp) {
      scrollController.pageUp();
      return true;
    }
    if (event.logicalKey == LogicalKey.pageDown) {
      scrollController.pageDown();
      return true;
    }
    if (event.modifiers.ctrl && event.logicalKey == LogicalKey.keyP) {
      _showProxySettingsOverlay();
      return true;
    }
    return false;
  }

  void _toggleWorkMode() {
    setState(() {
      mode = mode == .manual ? .auto : .manual;
    });
  }

  void _onSubmitted(String input) {
    try {
      var addLinks = _parse(input);
      textController.clear();
      setState(() {
        packController.enqueueAll(addLinks);
      });
    } catch (e) {
      setState(() {
        errMsg = e.toString();
      });
    }
  }

  List<NovelLink> _parse(String value) {
    value = value.trim();
    var parts = value.split(RegExp("\\s+"));
    List<NovelLink> links = [];
    for (var url in parts) {
      url = url.trim();
      if (url.isEmpty) continue;
      var s = LightNovelSource.detectSource(url);
      if (s == null) {
        throw "不支持此链接: $url";
      } else {
        links.add(NovelLink(url, s));
      }
    }
    return links;
  }

  Future<(List<Volume>, PackSettings?)> _resolveManualSettings(
    Catalog catalog,
  ) {
    final result = Completer<(List<Volume>, PackSettings?)>();
    void finish(List<Volume> volumes, PackSettings? settings) {
      if (result.isCompleted) return;
      _closeAllOverlays();
      result.complete((volumes, settings));
    }

    _showSelectChapterOverlay(catalog, finish);
    return result.future;
  }

  (List<Volume>, PackSettings) _defaultSettings(Catalog catalog) {
    var novel = catalog.novel;
    var chineseConvert = ChineseConvert.none;
    var volumes = catalog.volumes;
    if (novel is BiliNovel) {
      if (novel.sourceUrl.contains("tw.")) {
        chineseConvert = .s2t;
      }
    }
    var settings = PackSettings(chineseConvert: chineseConvert);
    return (volumes, settings);
  }

  void _openOverlay(OverlayEntry overlay) {
    if (_overlays.isEmpty) {
      _hideCursor();
    }
    _overlays.add(overlay);
    Overlay.of(context).insert(overlay);
  }

  void _hideCursor() {
    setState(() => focused = false);
    final terminal = TerminalBinding.instance.terminal;
    terminal.hideCursor();
  }

  void _closeOverlay(OverlayEntry overlay) {
    if (!_overlays.remove(overlay)) return;
    overlay.remove();
    if (_overlays.isEmpty) {
      _showCursor();
    }
  }

  void _showCursor() {
    setState(() => focused = true);
    final terminal = TerminalBinding.instance.terminal;
    terminal.showCursor();
  }

  void _popOverlay() {
    if (_overlays.isEmpty) return;
    _closeOverlay(_overlays.last);
  }

  void _closeAllOverlays() {
    while (_overlays.isNotEmpty) {
      _popOverlay();
    }
  }

  void _showSelectChapterOverlay(
    Catalog catalog,
    void Function(List<Volume>, PackSettings?) finish,
  ) {
    _openOverlay(
      OverlayEntry(
        opaque: true,
        maintainState: true,
        builder: (context) {
          return SelectChapterOverlay(
            catalog: catalog,
            onCancel: () {
              _popOverlay();
              finish(<Volume>[], null);
            },
            onConfirm: (selectedVolumes) {
              _showPackSettingsOverlay(catalog.novel, selectedVolumes, finish);
            },
          );
        },
      ),
    );
  }

  void _showPackSettingsOverlay(
    Novel novel,
    List<Volume> selectedVolumes,
    void Function(List<Volume>, PackSettings?) finish,
  ) {
    _openOverlay(
      OverlayEntry(
        opaque: true,
        maintainState: true,
        builder: (context) {
          return PackSettingsOverlay(
            novel: novel,
            onCancel: () {
              _popOverlay();
            },
            onConfirm: (settings) {
              _closeAllOverlays();
              finish(selectedVolumes, settings);
            },
          );
        },
      ),
    );
  }

  void _showProxySettingsOverlay() {
    _openOverlay(
      OverlayEntry(
        opaque: true,
        maintainState: true,
        builder: (context) {
          return ProxySettingsOverlay(
            proxyType: proxyType,
            proxyConfig: proxyConfig,
            onCancel: () {
              _popOverlay();
            },
            onConfirm: (type, config) {
              setState(() {
                proxyType = type;
                proxyConfig = config;
              });
              _popOverlay();
            },
          );
        },
      ),
    );
  }
}

enum WorkMode {
  manual("手动模式", "每次手动选择打包参数"),
  auto("自动模式", "每次自动使用默认参数");

  const WorkMode(this.label, this.desc);

  final String label;
  final String desc;
}

enum WorkStatus {
  idle("空闲中"),
  working("工作中");

  const WorkStatus(this.label);
  final String label;
}

enum ProxyType {
  none("不使用代理"),
  system("系统代理"),
  custom("自定义代理");

  final String label;
  const ProxyType(this.label);
}
