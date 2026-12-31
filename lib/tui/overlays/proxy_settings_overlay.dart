import 'package:bili_novel_packer/tui/components/clickable.dart';
import 'package:bili_novel_packer/tui/components/packer_app.dart';
import 'package:bili_novel_packer/tui/components/wrap.dart';
import 'package:bili_novel_packer/util/system_util.dart';
import 'package:nocterm/nocterm.dart';

class ProxySettingsOverlay extends StatefulComponent {
  final ProxyType proxyType;
  final ProxyConfig? proxyConfig;
  final void Function()? onCancel;
  final void Function(ProxyType type, ProxyConfig? config)? onConfirm;

  ProxySettingsOverlay({
    super.key,
    required this.proxyType,
    this.proxyConfig,
    this.onCancel,
    this.onConfirm,
  });

  @override
  State<StatefulComponent> createState() => _ProxySettingsState();
}

class _ProxySettingsState extends State<ProxySettingsOverlay> {
  ProxyConfig? systemProxy;
  late ProxyType hoverProxyType = component.proxyType;
  String? errorText;
  final TextEditingController controller = TextEditingController();

  @override
  void initState() {
    final config = component.proxyConfig;
    if (config != null) {
      final host = config.host.contains(':') ? '[${config.host}]' : config.host;
      controller.text = '$host:${config.port}';
    }
    getSystemProxy().then((config) {
      if (!mounted) return;
      setState(() => systemProxy = config);
    });
  }

  @override
  Component build(BuildContext context) {
    return Container(
      padding: EdgeInsets.all(1),
      constraints: BoxConstraints.expand(),
      decoration: BoxDecoration(border: BoxBorder.all()),
      child: Focusable(
        focused: true,
        onKeyEvent: _onKeyEvent,
        child: Column(
          crossAxisAlignment: .center,
          children: [
            Text("代理设置", style: TextStyle()),
            SizedBox(height: 2),
            _buildProxyOptions(context),
            _buildHelpText(context),
          ],
        ),
      ),
    );
  }

  bool _onKeyEvent(KeyboardEvent event) {
    if (event.logicalKey == LogicalKey.arrowDown ||
        event.logicalKey == LogicalKey.digit2) {
      _hoverDown();
      return true;
    }
    if (event.logicalKey == LogicalKey.arrowUp ||
        event.logicalKey == LogicalKey.digit8) {
      _hoverUp();
      return true;
    }
    if (event.logicalKey == LogicalKey.enter) {
      _confirm();
      return true;
    }
    if (event.logicalKey == LogicalKey.escape) {
      _cancel();
      return true;
    }
    return false;
  }

  Component _buildProxyOptions(BuildContext context) {
    var theme = TuiTheme.of(context);
    return SizedBox(
      width: 35,
      child: Column(
        crossAxisAlignment: .start,
        children: [
          // 1. 无代理
          _buildNoneProxy(theme),
          SizedBox(height: 1),

          // 2.系统代理
          _buildSystemProxy(theme),
          SizedBox(height: 1),

          // 3. 自定义
          _buildCustomProxy(theme),
          SizedBox(
            height: 1,
            child: hoverProxyType == .custom && errorText != null
                ? Padding(
                    padding: EdgeInsets.only(left: 1),
                    child: Text(
                      errorText!,
                      style: TextStyle(color: theme.error),
                    ),
                  )
                : null,
          ),
        ],
      ),
    );
  }

  Component _buildNoneProxy(TuiThemeData theme) {
    return Clickable(
      onClick: () => setState(() => hoverProxyType = .none),
      builder: (_) => Column(
        crossAxisAlignment: .stretch,
        children: [
          _SelectionBox(
            selected: hoverProxyType == .none,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 1),
              child: Text("不使用"),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 1),
            child: Text(
              "不使用代理",
              style: TextStyle(color: theme.outlineVariant),
            ),
          ),
        ],
      ),
    );
  }

  Component _buildSystemProxy(TuiThemeData theme) {
    return Clickable(
      onClick: () => setState(() => hoverProxyType = .system),
      builder: (_) => Column(
        crossAxisAlignment: .stretch,
        children: [
          _SelectionBox(
            selected: hoverProxyType == .system,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 1),
              child: RichText(
                text: TextSpan(
                  children: [
                    TextSpan(text: "系统代理"),
                    if (systemProxy == null)
                      TextSpan(
                        text: "(无)",
                        style: TextStyle(color: theme.outlineVariant),
                      )
                    else
                      TextSpan(
                        text: "(${systemProxy!.host}:${systemProxy!.port})",
                        style: TextStyle(color: theme.outlineVariant),
                      ),
                  ],
                ),
              ),
            ),
          ),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: 1),
            child: Text(
              "跟随系统代理",
              style: TextStyle(color: theme.outlineVariant),
            ),
          ),
        ],
      ),
    );
  }

  Component _buildCustomProxy(TuiThemeData theme) {
    return Clickable(
      onClick: () => setState(() => hoverProxyType = .custom),
      builder: (_) => Column(
        crossAxisAlignment: .stretch,
        children: [
          _SelectionBox(
            selected: false,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 1),
              child: Text("自定义代理"),
            ),
          ),
          _SelectionBox(
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 1),
              child: Row(
                mainAxisSize: .min,
                children: [
                  Text("› "),
                  Expanded(
                    child: TextField(
                      controller: controller,
                      focused: hoverProxyType == .custom,
                      onChanged: (_) {
                        if (errorText != null) setState(() => errorText = null);
                      },
                      onSubmitted: (value) {
                        _confirm();
                      },
                    ),
                  ),
                ],
              ),
            ),
            selected: hoverProxyType == .custom,
          ),
        ],
      ),
    );
  }

  Component _buildHelpText(
    BuildContext context,
  ) {
    return Wrap(
      alignment: .center,
      spacing: const SizedBox(width: 2, height: 0),
      crossAxisAlignment: .center,
      children: [
        _helpHint("↑/↓: ", "导航"),
        _helpAction("Enter: ", "确认", _confirm),
        _helpAction("Esc: ", "取消", _cancel),
      ],
    );
  }

  Component _helpHint(String key, String desc) {
    var theme = TuiTheme.of(context);
    return Row(
      mainAxisSize: .min,
      children: [
        Text(
          key,
          style: TextStyle(color: theme.outlineVariant),
        ),
        Text(desc),
      ],
    );
  }

  Component _helpAction(
    String key,
    String desc,
    void Function() onClick,
  ) {
    var theme = TuiTheme.of(context);
    return Clickable(
      onClick: onClick,
      builder: (hover) => Row(
        mainAxisSize: .min,
        children: [
          Text(
            key,
            style: TextStyle(
              color: hover ? null : theme.outlineVariant,
              decoration: hover ? TextDecoration.underline : null,
            ),
          ),
          Text(
            desc,
            style: TextStyle(
              decoration: hover ? TextDecoration.underline : null,
            ),
          ),
        ],
      ),
    );
  }

  void _hoverUp() {
    if (hoverProxyType == .none) {
      setState(() => hoverProxyType = .custom);
    } else if (hoverProxyType == .system) {
      setState(() => hoverProxyType = .none);
    } else if (hoverProxyType == .custom) {
      setState(() => hoverProxyType = .system);
    }
  }

  void _hoverDown() {
    if (hoverProxyType == .none) {
      setState(() => hoverProxyType = .system);
    } else if (hoverProxyType == .system) {
      setState(() => hoverProxyType = .custom);
    } else if (hoverProxyType == .custom) {
      setState(() => hoverProxyType = .none);
    }
  }

  void _confirm() {
    if (hoverProxyType == .none) {
      component.onConfirm?.call(hoverProxyType, null);
    } else if (hoverProxyType == .system) {
      component.onConfirm?.call(hoverProxyType, systemProxy);
    } else {
      final ProxyConfig config;
      try {
        config = ProxyConfig.parse(controller.text);
      } on FormatException catch (e) {
        setState(() => errorText = e.message);
        return;
      }
      component.onConfirm?.call(hoverProxyType, config);
    }
  }

  void _cancel() {
    component.onCancel?.call();
  }
}

class _SelectionBox extends StatelessComponent {
  final bool selected;
  final Component child;

  const _SelectionBox({
    required this.selected,
    required this.child,
  });

  @override
  Component build(BuildContext context) {
    if (!selected) return child;
    final theme = TuiTheme.of(context);
    return ColoredBox(
      color: Colors.brightWhite,
      foregroundColor: theme.background,
      obscure: true,
      child: child,
    );
  }
}
