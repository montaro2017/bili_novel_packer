# BiliNovel 图片验证码

这里保存搜索验证页的样本图片，格式为 61x22 的 PNG，内容为 4 位小写字母或数字。

## 使用

在仓库根目录运行：

```powershell
# 识别并输出 file,code,confidence（不修改图片）
dart run tools/bilinovel_checkcode.dart

# 识别并更新本目录下的 recognition_results.csv
dart run tools/bilinovel_checkcode.dart --csv

# 可选：按识别结果重命名图片；有冲突时不修改任何文件
dart run tools/bilinovel_checkcode.dart --rename
```

也可以直接调用 `BiliNovelCaptchaRecognizer`：

```dart
final recognizer = BiliNovelCaptchaRecognizer();
final result = recognizer.recognizeFile('tools/bilinovel-checkcodes/001.png');
if (result.isComplete) {
  print(result.code); // ua2h
}
```

实现位于 `lib/light_novel/bili_novel/bili_novel_captcha_recognizer.dart`，字形模板位于同目录的
`bili_novel_captcha_templates.dart`。搜索流程中的自动填写由
`bili_novel_checkcode_interceptor.dart` 调用。
