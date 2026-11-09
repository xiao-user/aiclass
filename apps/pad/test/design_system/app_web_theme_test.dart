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
    expect(RegExp('--button: #1cb0f6;').allMatches(html), hasLength(2));
    expect(html, contains('--button-ink: #ffffff;'));
    final darkInk =
        (AppTheme.dark().colorScheme.onSurface.toARGB32() & 0xFFFFFF)
            .toRadixString(16)
            .padLeft(6, '0');
    expect(html, contains('--ink: #$darkInk;'));
    expect(html, contains('{{CONTENT}}'), reason: '主题映射不改 AI 内容插槽');
    expect(html, contains('--body-size: ${AppFontSizes.readingBody}px;'));
    expect(html, contains('--label-size: ${AppFontSizes.labelLarge}px;'));
    expect(html, isNot(contains('{{BODY_FONT_SIZE}}')));
    expect(html, isNot(contains('{{PAGE_TITLE_SIZE}}')));
  });
}
