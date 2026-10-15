import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('真实互动网页外壳的两套颜色全部由主题生成，不留未解析变量', () async {
    final template = await rootBundle.loadString(
      'assets/web/interactive_shell.html',
    );
    final html = AppWebTheme.apply(template);
    expect(html, isNot(contains('{{LIGHT_')));
    expect(html, isNot(contains('{{DARK_')));
    expect(html, contains('--button: #1cb0f6;'));
    expect(html, contains('--button: #49c0f8;'));
    expect(html, contains('--button-ink: #ffffff;'));
    expect(html, contains('--ink: #f1f7fb;'));
    expect(html, contains('{{CONTENT}}'), reason: '主题映射不改 AI 内容插槽');
  });
}
