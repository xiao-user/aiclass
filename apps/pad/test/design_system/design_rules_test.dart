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
      'ClipRSuperellipse(borderRadius: AppRadii.card …)，不描边（03 第 2.7 节）；'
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

/// 性能守卫管的目录：枢纽页的组件、图谱、坞的外壳——低配安卓平板上最容易掉帧的地方。
/// 规则与理由见 docs/tech/performance.md 第 2 节。
const _perfScopes = [
  'lib/design_system/hub/',
  'lib/features/graph/',
  'lib/app/shell/',
];

/// 唯一允许开离屏遮罩层的地方：只有装不下的方向才有遮罩，没有渐隐的边零成本。
const _edgeFade = 'lib/design_system/hub/hub_edge_fade.dart';

final _perfRules = <_Rule>[
  _Rule(
    '离屏层或模糊',
    RegExp(
      r'\bsaveLayer\(|\bMaskFilter\b|\bImageFilter\b|\bBackdropFilter\b|\bColorFiltered\b',
    ),
    '枢纽页和图谱里不开离屏层、不用模糊：变淡在绘制时乘透明度（Color.dimmed），'
        '柔和的投影用几层实心形状叠（HubPanel 的前层）；性能规则 4',
  ),
  _Rule(
    '遮罩层',
    RegExp(r'\bShaderMask(?:Layer)?\b'),
    '遮罩是离屏层，只有 HubEdgeFade（装不下的方向才有，没有渐隐的边零成本）可以用；性能规则 4',
    allowed: {_edgeFade},
  ),
  _Rule(
    '透明度层',
    RegExp(r'\b(?:Opacity|AnimatedOpacity|FadeTransition)\('),
    '每个变淡的节点一个离屏层，285 个节点就是 285 层：把不透明度传给要画的东西，'
        '绘制时乘进颜色（HubGraphOrb.opacity、Color.dimmed）；性能规则 4',
  ),
  _Rule(
    '投影用了 BoxShadow',
    RegExp(r'\bBoxShadow\('),
    '带模糊的投影是离屏的高斯模糊：用几层实心形状叠（HubPanel 的前层）；性能规则 4',
  ),
  _Rule(
    '自己跑的持续动画',
    RegExp(r'\.repeat\(|\bTimer\.periodic\b'),
    '装饰性的持续动画走 AmbientClock（PerfScope 提供，低帧率、可停）；'
        '选中反馈只演有限圈数，用 forward() 而不是 repeat()；性能规则 2、3',
  ),
];

List<String> _perfViolations(String path, String code) {
  if (!_perfScopes.any(path.startsWith)) return const [];
  final found = <String>[];
  for (final rule in _perfRules) {
    if (rule.allowed.contains(path)) continue;
    for (final m in rule.pattern.allMatches(code)) {
      found.add(
        '$path:${_lineOf(code, m.start)}  ${m.group(0)}  ← ${rule.id}：${rule.hint}',
      );
    }
  }
  return found;
}

/// 内容本身的线——不是"用线分层级"，所以可以画（03 第 2.7 节的例外 2）：
/// 取景界面的快门圆环、整页识别里每道题的框、四边形编辑的拖动手柄、函数图的坐标框、
/// 题目里数据表的表格线。别的地方要分层级，用间距和块。
const _contentLines = {
  'lib/features/capture/presentation/camera_capture_page.dart',
  'lib/features/capture/presentation/widgets/page_regions_view.dart',
  'lib/features/capture/presentation/widgets/quad_editor.dart',
  'lib/features/tutor/presentation/widgets/function_plot_view.dart',
  'lib/shared/widgets/problem_table_view.dart',
};

/// 不描边的组件（03 第 2.7 节）：这些设计系统组件的文件里不能再出现描边 / 分隔线。
/// 焦点环和选中指示环在别的文件里（输入框的焦点环在 AppTextField 的样式里、头像 / 笔色 / 徽章的选中圈）。
const _borderlessComponents = [
  'lib/design_system/widgets/app_card.dart',
  'lib/design_system/widgets/app_chip.dart',
  'lib/design_system/widgets/app_segmented.dart',
  'lib/design_system/widgets/app_list.dart',
  'lib/design_system/widgets/choice_tile.dart',
  'lib/design_system/widgets/option_tile.dart',
  'lib/design_system/widgets/pin_pad.dart',
  'lib/design_system/widgets/app_floating_panel.dart',
  'lib/design_system/widgets/app_toast.dart',
  'lib/design_system/widgets/tutor_composer.dart',
  'lib/design_system/layout/action_bar.dart',
  'lib/design_system/layout/study_layout.dart',
];

const _lineHint =
    '层级用块和间距，不用线（03 第 2.7 节）：相邻的东西靠间距分开，需要"装起来"的放进 AppCard；'
    '选中靠底色加对勾，出错靠纠正浅底加文字。内容本身的线（表格线、函数图、取景框）登记在 _contentLines 里并写明理由';

final _lineRe = RegExp(
  r'\bBorderSide\(|\bBorder\.all\(|\bBorder\(|\bTableBorder\b|\bAppDivider\b|\bFDivider\b|'
  r'\b(?:Vertical)?Divider\(|\bTextDecoration\.underline\b',
);

final _rules = <_Rule>[
  _Rule('页面里画了线（描边 / 分隔线 / 下划线）', _lineRe, _lineHint, allowed: _contentLines),
  _Rule(
    '描边按钮',
    RegExp(r'\bAppButton\.outline\b|\bAppButtonKind\.outlined\b'),
    '设计系统没有描边按钮：并列的备选用 AppButton.secondary，更轻的用 AppButton.text（03 第 3.1 节）',
  ),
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
  final found = <String>[
    ..._shapeViolations(path, code),
    ..._perfViolations(path, code),
  ];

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
    for (final rule in [..._rules, ..._perfRules]) {
      for (final path in rule.allowed) {
        expect(existing, contains(path), reason: '${rule.id} 豁免了不存在的 $path');
      }
    }
  });

  test('不描边的设计系统组件里没有线（描边 / 分隔线 / 带描边的形状）', () {
    final found = <String>[];
    final existing = _sources().map(_relative).toSet();
    for (final path in _borderlessComponents) {
      expect(existing, contains(path), reason: '清单里的 $path 不存在');
      final code = _stripComments(File(path).readAsStringSync());
      for (final m in RegExp(
        '${_lineRe.pattern}|\\bAppShapes\\.withSide\\(|\\bside\\s*:',
      ).allMatches(code)) {
        found.add('$path:${_lineOf(code, m.start)}  ${m.group(0)}');
      }
    }
    expect(
      found,
      isEmpty,
      reason:
          '\n${found.join('\n')}\n\n$_lineHint\n'
          '焦点环、选中指示环、内容本身的线不在这些文件里；确实要例外，先想是不是该补令牌或组件。',
    );
  });

  test('设计系统里没有 AppDivider 和描边按钮了', () {
    final all = _sources().map((f) => f.readAsStringSync()).join('\n');
    expect(all, isNot(contains('class AppDivider')));
    expect(all, isNot(contains('AppButtonKind { filled, tonal, outlined')));
    expect(all, isNot(contains('AppButton.outline(')));
  });

  test('性能守卫管的目录都真实存在', () {
    for (final scope in _perfScopes) {
      expect(Directory(scope).existsSync(), isTrue, reason: scope);
    }
  });

  group('性能守卫本身有效：抓得到离屏层、模糊和自己跑的循环动画', () {
    const hubFile = 'lib/design_system/hub/hub_block.dart';
    const graphFile = 'lib/features/graph/presentation/widgets/skill_map.dart';
    const shellFile = 'lib/app/shell/hub_shell.dart';

    final bad = <String, String>{
      '透明度层 Opacity': 'Opacity(opacity: .5, child: a)',
      '透明度层 AnimatedOpacity':
          'AnimatedOpacity(opacity: dimmed ? .28 : 1, duration: d, child: a)',
      '透明度层 FadeTransition': 'FadeTransition(opacity: anim, child: a)',
      '模糊 BackdropFilter': 'BackdropFilter(filter: f, child: a)',
      '模糊 ImageFilter': 'ImageFilter.blur(sigmaX: 8, sigmaY: 8)',
      '模糊 MaskFilter': 'Paint()..maskFilter = MaskFilter.blur(s, 8)',
      '离屏 saveLayer': 'canvas.saveLayer(rect, Paint())',
      '遮罩 ShaderMask': 'ShaderMask(shaderCallback: cb, child: a)',
      '遮罩层 ShaderMaskLayer': 'final layer = ShaderMaskLayer();',
      '带模糊的 BoxShadow': 'BoxShadow(color: c, blurRadius: 32)',
      '无限循环 repeat': '_controller.repeat()',
      '无限循环（来回） repeat reverse': '_controller.repeat(reverse: true)',
      '自己的定时器': 'Timer.periodic(const Duration(seconds: 1), tick)',
    };
    for (final entry in bad.entries) {
      for (final path in [hubFile, graphFile, shellFile]) {
        test('${entry.key}（$path）', () {
          expect(
            findViolations(path, entry.value),
            isNotEmpty,
            reason: '应该被抓住：${entry.value}',
          );
        });
      }
    }

    final good = <String, String>{
      '变淡乘进颜色': 'color: HubPalette.onHub.dimmed(opacity)',
      '参数名叫 opacity': 'HubGraphOrb(opacity: dimmed ? .28 : 1)',
      '一次性动画': '_controller.forward(from: 0)',
      '实心形状的投影': 'canvas.drawPath(shape.getOuterPath(r), Paint()..color = c)',
      '颜色里带透明度': 'color.withValues(alpha: .4)',
    };
    for (final entry in good.entries) {
      test('不误报：${entry.key}', () {
        expect(
          findViolations(hubFile, entry.value),
          isEmpty,
          reason: '不该报：${entry.value}',
        );
      });
    }

    test('范围之外不管：别的功能里用 Opacity 和 repeat 不报', () {
      const other = 'lib/features/practice/presentation/practice_page.dart';
      expect(
        findViolations(other, 'Opacity(opacity: .5, child: a); c.repeat();'),
        isEmpty,
      );
      // 设计系统别的目录（widgets）也不在范围内：它们是按需用的通用组件
      expect(
        findViolations(
          'lib/design_system/widgets/app_toast.dart',
          'Opacity(opacity: .5, child: a)',
        ),
        isEmpty,
      );
    });

    test('HubEdgeFade 是唯一可以开遮罩层的地方，而且只豁免遮罩这一条', () {
      expect(findViolations(_edgeFade, 'ShaderMaskLayer()'), isEmpty);
      expect(findViolations(_edgeFade, 'ShaderMask(child: a)'), isEmpty);
      expect(
        findViolations(_edgeFade, 'Opacity(opacity: .5, child: a)'),
        isNotEmpty,
      );
      expect(findViolations(_edgeFade, 'BackdropFilter(child: a)'), isNotEmpty);
    });

    test('报告里带文件名、行号和性能规则的出处', () {
      final v = findViolations(hubFile, '\n\nOpacity(opacity: .5, child: a)');
      expect(v.single, contains('$hubFile:3'));
      expect(v.single, contains('性能规则'));
    });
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
      '描边 BorderSide':
          'ShapeDecoration(shape: AppShapes.of(r, side: BorderSide(color: c)))',
      '描边 Border.all':
          'BoxDecoration(shape: BoxShape.circle, border: Border.all(color: c))',
      '单边线 Border(top)':
          'BoxDecoration(border: Border(top: BorderSide(color: c)))',
      '表格线 TableBorder': 'Table(border: TableBorder.all(color: c))',
      '分隔线 AppDivider': 'const AppDivider()',
      '分隔线 FDivider': 'FDivider(axis: Axis.horizontal)',
      '分隔线 Divider': 'Divider(height: 1)',
      '竖分隔线 VerticalDivider': 'const VerticalDivider()',
      '下划线': 'TextStyle(decoration: TextDecoration.underline)',
      '描边按钮 outline': "AppButton.outline(label: 'x', onPressed: () {})",
      '描边按钮 kind': 'AppButton(kind: AppButtonKind.outlined, label: "x")',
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
      '没有描边的超椭圆': 'ShapeDecoration(shape: AppShapes.of(AppRadii.control))',
      '无描边的形状参数': 'StadiumBorder(side: BorderSide.none)',
      '名字里带 Border 的形状不算线': 'CircleBorder(), SuperellipseInputBorder(a: b)',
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

    test('内容本身的线登记在 _contentLines 里，而且只豁免"线"这一条', () {
      for (final path in _contentLines) {
        expect(
          findViolations(path, 'BorderSide(color: c); TableBorder.all()'),
          isEmpty,
          reason: path,
        );
        expect(
          findViolations(path, "AppButton.outline(label: 'x')"),
          isNotEmpty,
          reason: '$path 里的描边按钮不在豁免内',
        );
      }
    });

    test('页面里画线的报告说明了该怎么办', () {
      final v = findViolations(page, '\n\nconst AppDivider()');
      expect(v.single, contains('$page:3'));
      expect(v.single, contains('间距'));
      expect(v.single, contains('AppCard'));
    });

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
