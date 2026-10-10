// 设计系统的守卫：页面代码不能绕过设计系统。
//
// 规范见 docs/product/03-design-system.md。违规时测试失败，并说明该用什么代替。
// 确实需要例外的文件写在各条规则的 allowed 里，并说明理由；先想清楚是不是该补令牌或组件。
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

class _Rule {
  const _Rule(this.id, this.pattern, this.hint, {this.allowed = const {}});

  final String id;
  final RegExp pattern;
  final String hint;

  /// 豁免的文件（相对工程根目录，用 / 分隔）。
  final Set<String> allowed;
}

/// 合成"示例照片"：画的是真实世界里的纸张和墨水，不是界面。
const _photoFactory = 'lib/features/capture/data/sample_photo_factory.dart';

/// 手写画布：画布本身是"纸"，导出识别图有固定的黑白配色，与主题无关。
const _inkCanvas = 'lib/shared/ink/ink_canvas.dart';

/// 音效播放：唯一直接用 `audioplayers` 的地方（放在 `SoundPlayer` 接口后面，可以整体换掉）。
const _soundPlayer = 'lib/shared/feedback/audioplayers_sound_player.dart';

/// 应用根：`MaterialApp` 在这里创建（路由、主题、本地化），所以要引入 Material。
const _appRoot = 'lib/app/app.dart';

/// forui 的适配层：forui 的样式表（`FButtonStyle`、`FCardStyle`……）只收 `BoxDecoration` 和
/// `BorderRadius`，这些组件内部的面画不成超椭圆；只有这个目录可以写圆弧圆角（03-design-system 第 2.3 节）。
const _foruiAdapters = 'lib/design_system/forui/';

/// 圆角面一律是超椭圆（苹果的连续圆角）：不用圆弧圆角的 `ClipRRect`、`RoundedRectangleBorder`、
/// 带 `borderRadius` 的 `BoxDecoration`。设计系统和页面都受限，只有 [_foruiAdapters] 例外。
List<String> _shapeViolations(String path, String code) {
  if (path.startsWith(_foruiAdapters)) return const [];
  const hint =
      '圆角面一律是超椭圆：画底用 ShapeDecoration(shape: AppShapes.card …)，裁内容用 '
      'ClipRSuperellipse(borderRadius: AppRadii.card …)，描边放进形状 AppShapes.of(radius, side: …)；'
      '胶囊 AppShapes.pill 和圆 CircleBorder 不受限';
  final found = <String>[];
  for (final m in RegExp(
    r'\bClipRRect\(|\bRoundedRectangleBorder\(',
  ).allMatches(code)) {
    found.add('$path:${_lineOf(code, m.start)}  ${m.group(0)}  ← 圆弧圆角：$hint');
  }
  for (final m in RegExp(r'\bBoxDecoration\(').allMatches(code)) {
    final args = _arguments(code, m.end - 1) ?? '';
    if (RegExp(r'\bborderRadius\s*:').hasMatch(args)) {
      found.add(
        '$path:${_lineOf(code, m.start)}  BoxDecoration(… borderRadius …)  ← 圆弧圆角：$hint',
      );
    }
  }
  return found;
}

final _rules = <_Rule>[
  _Rule(
    '引入了 Material / Cupertino / forui',
    RegExp(
      r'''import\s+['"]package:(?:material_ui|cupertino_ui|forui|forui_lucide)/'''
      r'''|import\s+['"]package:flutter/(?:material|cupertino)\.dart''',
    ),
    '页面只引入 flutter/widgets.dart 和 design_system；需要的组件还没有，就先补进 design_system '
        '（底层的 forui 只在 lib/design_system/ 里用，见 03-design-system 第 8 节）',
    allowed: {_appRoot},
  ),
  _Rule(
    '原生按钮',
    RegExp(
      r'\b(FilledButton|OutlinedButton|TextButton|ElevatedButton|IconButton)\b',
    ),
    '用 AppButton / AppIconButton（见 design_system/widgets/app_button.dart）',
  ),
  _Rule(
    '原生弹窗、面板、提示条、菜单',
    RegExp(
      r'\b(showDialog|AlertDialog|SimpleDialog|showGeneralDialog|'
      r'showModalBottomSheet|showBottomSheet|SnackBar|showSnackBar|'
      r'PopupMenuButton)\b',
    ),
    '用 showAppConfirm / showAppDialog / showAppSheet / showAppToast / AppMenuButton',
  ),
  _Rule(
    '原始颜色',
    RegExp(r'\bColors\.(?!transparent\b)\w+|\bColor\(\s*0x'),
    '颜色传语气 AppTone，或取 ColorScheme / AppColors；深色取景界面用 AppCameraColors',
    allowed: {_photoFactory, _inkCanvas},
  ),
  _Rule(
    '直接播放声音或触感',
    RegExp(
      r'\bHapticFeedback\b|\bSystemSound\b|package:audioplayers/|\bAudioPlayer\b',
    ),
    '声音和触感只能通过 context.feedback.fire(FeedbackEvent.xxx)（design_system/feedback/），'
        '这样才会遵守设置、安静时段和"只在庆祝区响"',
    allowed: {_soundPlayer},
  ),
  _Rule(
    '动画曲线',
    RegExp(r'\bCurves\.\w+'),
    '用 AppMotion.standard / enter / exit / bounce',
  ),
  _Rule(
    '动画时长',
    RegExp(r'\bduration\s*:\s*(const\s+)?Duration\('),
    '用 context.motion(AppMotion.fast / normal / slow …)，这样会尊重"减少动态效果"',
  ),
  _Rule(
    '字号和文字样式',
    RegExp(r'\bfontSize\s*:|\bTextStyle\('),
    '用 context.textStyles.<角色>，需要改颜色时 copyWith(color: …)',
    allowed: {_photoFactory},
  ),
  _Rule(
    '数字圆角',
    RegExp(r'\b(?:Border)?Radius\.circular\(\s*\d'),
    '用 AppRadii 的令牌（xs / s / m / l / xl / control / card / panel / pill）',
    allowed: {_photoFactory},
  ),
  _Rule(
    '数字图标尺寸',
    RegExp(r'\b(?:icon)?[sS]ize\s*:\s*\d'),
    '用 AppIconSizes（xs 16 / s 20 / m 24 / l 32 / xl 48 / xxl 64 / hero 96）',
  ),
  _Rule(
    '空白占位用了数字',
    RegExp(r'SizedBox\(\s*(?:width|height)\s*:\s*\d+(?:\.\d+)?\s*,?\s*\)'),
    '用 AppSpacing 的令牌',
  ),
  _Rule(
    'Wrap / Grid 的间距用了数字',
    RegExp(
      r'\b(?:spacing|runSpacing|mainAxisSpacing|crossAxisSpacing)\s*:\s*[1-9]\d*(?:\.\d+)?\b',
    ),
    '用 AppSpacing 的令牌',
  ),
  _Rule(
    '间距令牌拼凑了数字',
    RegExp(r'\bAppSpacing\.\w+\s*[+\-]\s*\d'),
    '间距都在 4 dp 格上：换成相邻的令牌，或者补一个令牌',
  ),
  _Rule(
    '直接用 Material 自动派生的颜色',
    RegExp(
      r'\b(?:colors|colorScheme|scheme)\.'
      r'(?:secondary|tertiary|error|onSecondary|onTertiary|onError)\w*',
    ),
    'secondary / tertiary 是按种子色自动派生的（曾经变成粉色）；语气用 context.tone(AppTone.xxx)',
  ),
  _Rule(
    '直接用学习语义色',
    RegExp(
      r'\bappColors\.(?:success|hint|corrective|summary|'
      r'onSuccess|onHint|onCorrective|onSummary)\w*',
    ),
    '用 context.tone(AppTone.xxx)（.container / .onContainer / .accent）',
  ),
];

/// 去掉注释（保留换行，行号不变）。
String _stripComments(String source) {
  final out = StringBuffer();
  var i = 0;
  while (i < source.length) {
    if (source.startsWith('//', i)) {
      while (i < source.length && source[i] != '\n') {
        out.write(' ');
        i++;
      }
    } else if (source.startsWith('/*', i)) {
      final end = source.indexOf('*/', i + 2);
      final stop = end == -1 ? source.length : end + 2;
      for (; i < stop; i++) {
        out.write(source[i] == '\n' ? '\n' : ' ');
      }
    } else {
      out.write(source[i]);
      i++;
    }
  }
  return out.toString();
}

int _lineOf(String text, int offset) =>
    '\n'.allMatches(text.substring(0, offset)).length + 1;

/// 括号配对，取出调用的参数文本。
String? _arguments(String text, int openParen) {
  var depth = 0;
  for (var i = openParen; i < text.length; i++) {
    if (text[i] == '(') depth++;
    if (text[i] == ')') {
      depth--;
      if (depth == 0) return text.substring(openParen + 1, i);
    }
  }
  return null;
}

/// 扫描一个文件，返回违规说明。[path] 相对工程根目录，用 / 分隔。
List<String> findViolations(String path, String source) {
  final code = _stripComments(source);
  final found = <String>[..._shapeViolations(path, code)];

  if (path.startsWith('lib/design_system/')) {
    // 设计系统只能依赖 Flutter 和自己：分层是 app → features → shared → design_system / core
    for (final m in RegExp(
      r'''import\s+['"](?:\.\./)+(?:features|shared|app|l10n)/''',
    ).allMatches(code)) {
      found.add(
        '$path:${_lineOf(code, m.start)}  ${m.group(0)}  ← 设计系统不能依赖上层模块',
      );
    }
    return found;
  }

  for (final rule in _rules) {
    if (rule.allowed.contains(path)) continue;
    for (final m in rule.pattern.allMatches(code)) {
      found.add(
        '$path:${_lineOf(code, m.start)}  ${m.group(0)}  ← ${rule.id}：${rule.hint}',
      );
    }
  }

  // EdgeInsets 里不能出现非零的数字
  for (final m in RegExp(
    r'EdgeInsets\.(?:all|symmetric|only|fromLTRB)\(',
  ).allMatches(code)) {
    final args = _arguments(code, m.end - 1) ?? '';
    for (final n in RegExp(
      r'(?<![\w.])(\d+(?:\.\d+)?)(?![\w.])',
    ).allMatches(args)) {
      if (double.parse(n.group(1)!) == 0) continue;
      found.add(
        '$path:${_lineOf(code, m.start)}  ${m.group(0)}…${n.group(1)}…  '
        '← 内边距用了数字：用 AppSpacing / AppInsets 的令牌',
      );
    }
  }
  return found;
}

Iterable<File> _sources() => Directory('lib')
    .listSync(recursive: true)
    .whereType<File>()
    .where((f) => f.path.endsWith('.dart'))
    .where((f) => !f.path.endsWith('.g.dart'))
    .where((f) => !f.path.endsWith('.freezed.dart'))
    .where(
      (f) => !f.path.replaceAll(r'\', '/').contains('lib/l10n/generated/'),
    );

String _relative(File f) => f.path.replaceAll(r'\', '/');

void main() {
  test('页面代码没有绕过设计系统', () {
    final violations = <String>[];
    for (final file in _sources()) {
      violations.addAll(
        findViolations(_relative(file), file.readAsStringSync()),
      );
    }
    expect(
      violations,
      isEmpty,
      reason:
          '\n${violations.join('\n')}\n\n'
          '规范见 docs/product/03-design-system.md。确实需要例外时，先想是不是该补令牌或组件；'
          '实在要例外，写进 test/design_system/design_rules_test.dart 对应规则的 allowed 并说明理由。',
    );
  });

  test('例外文件都真实存在（文件改名或删除后要同步清理）', () {
    final existing = _sources().map(_relative).toSet();
    for (final rule in _rules) {
      for (final path in rule.allowed) {
        expect(existing, contains(path), reason: '${rule.id} 豁免了不存在的 $path');
      }
    }
  });

  test('forui 适配层目录真实存在', () {
    expect(Directory(_foruiAdapters).existsSync(), isTrue);
  });

  group('守卫本身有效：抓得到违规', () {
    const page = 'lib/features/demo/presentation/demo_page.dart';

    final bad = <String, String>{
      '引入 Material': "import 'package:flutter/material.dart';",
      '引入 material_ui': "import 'package:material_ui/material_ui.dart';",
      '引入 material_ui（只取一部分）':
          "import 'package:material_ui/material_ui.dart' show Theme;",
      '引入 Cupertino': "import 'package:flutter/cupertino.dart';",
      '引入 cupertino_ui': "import 'package:cupertino_ui/cupertino_ui.dart';",
      '引入 forui': "import 'package:forui/forui.dart';",
      '引入 forui 图标': "import 'package:forui_lucide/forui_lucide.dart';",
      '原生按钮': "FilledButton(onPressed: () {}, child: const Text('x'))",
      '直接触感': 'HapticFeedback.lightImpact();',
      '直接用播放器': "import 'package:audioplayers/audioplayers.dart';",
      '原生按钮（带图标）': 'OutlinedButton.icon(onPressed: null, icon: a, label: b)',
      '原生图标按钮': 'IconButton.filledTonal(onPressed: null, icon: a)',
      '原生弹窗':
          'showDialog<void>(context: c, builder: (c) => const AlertDialog())',
      '原生底部面板': 'showModalBottomSheet<void>(context: c, builder: b)',
      '原生提示条':
          'ScaffoldMessenger.of(c).showSnackBar(const SnackBar(content: a))',
      '原生弹出菜单': 'PopupMenuButton<int>(itemBuilder: b)',
      '原始颜色 Colors': 'const x = Colors.white;',
      '原始颜色 Color(0x)': 'const x = Color(0xFF112233);',
      '动画曲线': 'curve: Curves.easeOut',
      '动画时长': 'duration: const Duration(milliseconds: 300)',
      '动画时长（没有 const）': 'duration: Duration(milliseconds: 300)',
      '字号': 'TextStyle(fontSize: 20)',
      '只写了 fontSize': 'copyWith(fontSize: 12)',
      '数字圆角': 'BorderRadius.circular(20)',
      '数字圆角 Radius': 'Radius.circular(8)',
      '数字图标尺寸': 'Icon(AppIcons.check, size: 18)',
      '数字图标尺寸 iconSize': 'IconButton(iconSize: 26)',
      '空白占位': 'const SizedBox(height: 8)',
      '空白占位（宽）': 'SizedBox(width: 12.5)',
      'Wrap 间距': 'Wrap(spacing: 6, children: c)',
      '间距令牌拼凑': 'AppSpacing.s + 2',
      '内边距 all': 'EdgeInsets.all(5)',
      '内边距 symmetric':
          'const EdgeInsets.symmetric(horizontal: AppSpacing.l, vertical: 10)',
      '内边距 fromLTRB': 'EdgeInsets.fromLTRB(AppSpacing.l, 0, 12, AppSpacing.s)',
      '内边距 only（多行）': 'EdgeInsets.only(\n  top: 2,\n)',
      '直接用 secondary 系列': 'context.colors.secondaryContainer',
      '直接用 tertiary 系列': 'scheme.onTertiaryContainer',
      '直接用 error 系列': 'context.colors.error',
      '直接用学习语义色': 'context.appColors.successContainer',
      '直接用学习语义色（提示）': 'appColors.onHintContainer',
      '圆弧圆角的裁剪': 'ClipRRect(borderRadius: AppRadii.card, child: a)',
      '圆弧圆角的形状': 'RoundedRectangleBorder(borderRadius: AppRadii.card)',
      '圆弧圆角的底': 'BoxDecoration(color: c, borderRadius: AppRadii.control)',
      '圆弧圆角的底（多行）': 'BoxDecoration(\n  color: c,\n  border: Border.all(color: d),\n  borderRadius: AppRadii.control,\n)',
    };
    for (final entry in bad.entries) {
      test(entry.key, () {
        expect(
          findViolations(page, entry.value),
          isNotEmpty,
          reason: '应该被抓住：${entry.value}',
        );
      });
    }

    final good = <String, String>{
      '只引入 widgets 和 services': "import 'package:flutter/widgets.dart';\nimport 'package:flutter/services.dart';",
      '引入设计系统': "import '../../design_system/design_system.dart';",
      'AppButton': "AppButton.primary(label: 'x', onPressed: () {})",
      'AppIconButton': "AppIconButton(icon: a, tooltip: 't', onPressed: null)",
      '语气': 'context.tone(AppTone.hint).onContainer',
      'Colors.transparent 不算颜色决定': 'color: Colors.transparent',
      '动画用令牌':
          'duration: context.motion(AppMotion.fast), curve: AppMotion.standard',
      '定时器里的时长': 'Timer(const Duration(seconds: 3), f)',
      '日期运算': 'today.add(Duration(days: i))',
      '文字角色': 'context.textStyles.titleMedium?.copyWith(color: c)',
      '圆角令牌': 'borderRadius: AppRadii.card, Radius.circular(AppRadii.xl)',
      '图标尺寸令牌': 'Icon(AppIcons.check, size: AppIconSizes.m)',
      '空白占位用令牌': 'const SizedBox(height: AppSpacing.m)',
      '带内容的 SizedBox 是尺寸不是空白': 'SizedBox(height: 220, child: image)',
      '内边距用令牌和 0':
          'EdgeInsets.fromLTRB(AppSpacing.l, 0, AppSpacing.l, AppSpacing.m)',
      'EdgeInsets.zero': 'padding: EdgeInsets.zero',
      '间距令牌相乘': 'constraints.maxWidth - AppSpacing.m * (columns - 1)',
      'AppColors 里的纸张和笔迹': 'context.appColors.paper, context.appColors.inkBlue',
      'ColorScheme 里的结构色':
          'context.colors.primary, context.colors.onSurfaceVariant',
      '带 App 前缀的名字不会误报': 'AppFilledButtonStyle, IconButtonTheme',
      '超椭圆的裁剪': 'ClipRSuperellipse(borderRadius: AppRadii.card, child: a)',
      '形状的底': 'ShapeDecoration(color: c, shape: AppShapes.card)',
      '带描边的超椭圆':
          'ShapeDecoration(shape: AppShapes.of(AppRadii.control, side: s))',
      '圆形的 BoxDecoration': 'BoxDecoration(color: c, shape: BoxShape.circle)',
      '只有渐变的 BoxDecoration': 'BoxDecoration(gradient: g)',
    };
    for (final entry in good.entries) {
      test('不误报：${entry.key}', () {
        expect(
          findViolations(page, entry.value),
          isEmpty,
          reason: '不该报：${entry.value}',
        );
      });
    }

    test('注释里提到的名字不算', () {
      const source = '''
// 不要直接用 FilledButton、Colors.red、Curves.easeIn
/// showDialog 改用 showAppDialog
/* EdgeInsets.all(5) 和 fontSize: 12 */
final ok = 1;
''';
      expect(findViolations(page, source), isEmpty);
    });

    test('报告里带文件名、行号和该用什么', () {
      final v = findViolations(
        page,
        '\n\nFilledButton(onPressed: null, child: a)',
      );
      expect(v.single, contains('$page:3'));
      expect(v.single, contains('AppButton'));
    });

    test('圆弧圆角：设计系统里也不行，只有 forui 适配层可以', () {
      const arc = 'BoxDecoration(borderRadius: AppRadii.control)';
      expect(
        findViolations('lib/design_system/widgets/x.dart', arc),
        isNotEmpty,
      );
      expect(
        findViolations('lib/design_system/hub/x.dart', 'ClipRRect(a)'),
        isNotEmpty,
      );
      expect(findViolations('lib/design_system/forui/x.dart', arc), isEmpty);
      expect(
        findViolations(
          'lib/design_system/forui/x.dart',
          'RoundedRectangleBorder()',
        ),
        isEmpty,
      );
    });

    test('设计系统自己不受这些限制', () {
      expect(
        findViolations(
          'lib/design_system/widgets/app_button.dart',
          'FilledButton(onPressed: null, child: a); Colors.white; EdgeInsets.all(5)',
        ),
        isEmpty,
      );
    });

    test('豁免文件只豁免对应的规则', () {
      // 示例照片合成可以用原始颜色和字号，但不能用原生按钮
      expect(
        findViolations(_photoFactory, 'Colors.white; TextStyle(fontSize: 40)'),
        isEmpty,
      );
      expect(
        findViolations(_photoFactory, 'FilledButton(onPressed: null)'),
        isNotEmpty,
      );
      expect(findViolations(_inkCanvas, 'Colors.white'), isEmpty);
      expect(findViolations(_inkCanvas, 'TextStyle(fontSize: 40)'), isNotEmpty);
    });

    test('只有应用根可以引入 Material，而且只豁免这一条规则', () {
      const material = "import 'package:material_ui/material_ui.dart';";
      expect(findViolations(_appRoot, material), isEmpty);
      expect(
        findViolations('lib/app/router/app_router.dart', material),
        isNotEmpty,
      );
      expect(
        findViolations(_appRoot, 'FilledButton(onPressed: null)'),
        isNotEmpty,
      );
    });

    test('设计系统可以引入 Material 和 forui（它们只允许在这里用）', () {
      expect(
        findViolations(
          'lib/design_system/widgets/x.dart',
          "import 'package:forui/forui.dart';\n"
              "import 'package:material_ui/material_ui.dart';",
        ),
        isEmpty,
      );
    });

    test('设计系统不能依赖 features / shared / app / l10n', () {
      for (final target in [
        'features/home/home.dart',
        'shared/x.dart',
        'app/a.dart',
        'l10n/l10n.dart',
      ]) {
        expect(
          findViolations(
            'lib/design_system/widgets/x.dart',
            "import '../../$target';",
          ),
          isNotEmpty,
          reason: target,
        );
      }
      expect(
        findViolations(
          'lib/design_system/widgets/x.dart',
          "import '../tokens.dart';\nimport 'package:flutter/material.dart';",
        ),
        isEmpty,
      );
    });
  });
}
