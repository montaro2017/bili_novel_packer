class PackSettings {
  // 添加标题
  final bool addTitle;

  // 分卷合并
  final bool combineVolume;

  // 繁简转换
  final ChineseConvert chineseConvert;

  // 自定义书名，用来解决部分书名太长的问题
  final String? customBookName;

  PackSettings({
    this.addTitle = false,
    this.combineVolume = false,
    this.chineseConvert = .none,
    this.customBookName,
  });

  @override
  String toString() {
    return 'addTitle = $addTitle, combineVolume = $combineVolume, chineseConvert = $chineseConvert, customBookName = $customBookName';
  }
}

enum ChineseConvert {
  none,
  t2s,
  s2t,
}
