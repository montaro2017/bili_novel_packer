class PackSettings {
  // 添加标题
  final bool addTitle;

  // 分卷合并
  final bool combineVolume;

  // 繁简转换
  final ChineseConvert chineseConvert;

  // 自定义书名，用来解决部分书名太长的问题
  final String? customTitle;

  PackSettings({
    this.addTitle = false,
    this.combineVolume = false,
    this.chineseConvert = .none,
    this.customTitle,
  });

  @override
  String toString() {
    return 'addTitle = $addTitle, combineVolume = $combineVolume, chineseConvert = $chineseConvert, customTitle = $customTitle';
  }
}

enum ChineseConvert {
  none("不转换"),
  t2s("转繁体"),
  s2t("转简体");

  final String label;
  const ChineseConvert(this.label);

  @override
  String toString() => label;
}
