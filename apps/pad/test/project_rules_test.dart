import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

typedef _Span = ({int start, int end});

const _package = 'package:aiclass_pad/';
const _clockFile = 'lib/core/utils/clock.dart';
const _generatedL10n = 'lib/l10n/generated/';
const _commentRoots = ['lib', 'test', 'integration_test', 'test_driver'];
const _allowedComments = <String, Set<String>>{};

final _directive = RegExp(
  r'''^\s*(?:import|export)\s+['"]([^'"]+)['"]''',
  multiLine: true,
);
final _feature = RegExp(r'^lib/features/(\w+)/(.+)$');
final _wallClock = RegExp(r'\bDateTime\.(?:now|timestamp)\(');
final _initState = RegExp(r'\bvoid\s+initState\s*\(\s*\)\s*\{');
final _deferredCall = RegExp(
  r'\b(?:addPostFrameCallback|scheduleMicrotask|microtask|delayed|Future|'
  r'Timer|periodic|addListener|addStatusListener|listen|then|whenComplete)\(',
);
final _contextUse = RegExp(r'\bcontext\b');
final _toolDirective = RegExp(
  r'^//\s*(?:ignore(?:_for_file)?:|coverage:ignore|dart format (?:off|on)\b|@dart\s*=)',
);
final _identifierChar = RegExp(r'[\w$]');
final _generatedHeader = RegExp('generated|do not edit', caseSensitive: false);
final _licenseHeader = RegExp('copyright|license|spdx', caseSensitive: false);
final _recoveryClause = RegExp(
  r'\}\s*(?:on\s+[\w<>?., ]+?(?:\s+catch\s*\([^()]*\))?|catch\s*\([^()]*\))\s*\{$',
);

List<String> featureBoundaryViolations(String path, String source) {
  final own = _feature.firstMatch(path)?.group(1);
  if (own == null) return const [];
  final code = _stripComments(source);
  final found = <String>[];
  for (final m in _directive.allMatches(code)) {
    final uri = m.group(1)!;
    final target = _resolve(path, uri);
    final other = target == null ? null : _feature.firstMatch(target);
    if (other == null || other.group(1) == own) continue;
    final feature = other.group(1)!;
    final rest = other.group(2)!;
    if (rest == '$feature.dart' || rest.startsWith('domain/')) continue;
    found.add(
      '$path:${_lineOf(code, m.start)}  $uri  ← 功能之间只经对方的公开出口 '
      'features/$feature/$feature.dart 或 domain/ 引用；要用的名字在公开出口里 export',
    );
  }
  return found;
}

List<String> wallClockViolations(String path, String source) {
  if (path == _clockFile) return const [];
  final code = _stripComments(source);
  return [
    for (final m in _wallClock.allMatches(code))
      '$path:${_lineOf(code, m.start)}  ${m.group(0)}  ← 时间从 clockProvider 取'
          '（测试才能拨时钟），测耗时用 Stopwatch',
  ];
}

List<String> initStateContextViolations(String path, String source) {
  final code = _stripComments(source);
  final found = <String>[];
  for (final m in _initState.allMatches(code)) {
    final open = m.end - 1;
    final close = _matching(code, open, '{', '}');
    final body = _blankDeferredCalls(code.substring(open, close));
    for (final use in _contextUse.allMatches(body)) {
      found.add(
        '$path:${_lineOf(code, open + use.start)}  initState 里用了 context  ← '
        '这时依赖还没建立：本地化、MediaQuery、主题、路由放到 didChangeDependencies，'
        '或包进 WidgetsBinding.instance.addPostFrameCallback',
      );
    }
  }
  return found;
}

List<String> cocoaPodsTraces(String iosDir) {
  final found = <String>[
    for (final name in const ['Podfile', 'Podfile.lock'])
      if (File('$iosDir/$name').existsSync()) '$iosDir/$name',
  ];
  final flutterDir = Directory('$iosDir/Flutter');
  final projectFiles = [
    File('$iosDir/Runner.xcodeproj/project.pbxproj'),
    File('$iosDir/Runner.xcworkspace/contents.xcworkspacedata'),
    if (flutterDir.existsSync())
      for (final entity in flutterDir.listSync())
        if (entity is File && entity.path.endsWith('.xcconfig')) entity,
  ];
  for (final file in projectFiles) {
    if (file.existsSync() && file.readAsStringSync().contains('Pods')) {
      found.add('${file.path} 引用了 Pods');
    }
  }
  return found;
}

List<String> commentViolations(
  String path,
  String source, {
  Map<String, Set<String>> allowed = _allowedComments,
}) {
  if (path.startsWith(_generatedL10n)) return const [];
  final comments = _dartComments(source);
  if (comments.isEmpty) return const [];
  final code = _blank(source, comments);
  final firstCode = code.length - code.trimLeft().length;
  String textOf(_Span comment) => source.substring(comment.start, comment.end);
  if (comments.first.start < firstCode &&
      _generatedHeader.hasMatch(textOf(comments.first))) {
    return const [];
  }
  final licensed = _licenseHeader.hasMatch(source.substring(0, firstCode));
  final found = <String>[];
  for (final comment in comments) {
    final text = textOf(comment);
    final before = code.substring(0, comment.start).trimRight();
    final tail = before.length > 300
        ? before.substring(before.length - 300)
        : before;
    if (_toolDirective.hasMatch(text) ||
        (comment.start < firstCode && licensed) ||
        _recoveryClause.hasMatch(tail) ||
        (allowed[path]?.contains(text.trim()) ?? false)) {
      continue;
    }
    found.add(
      '$path:${_lineOf(source, comment.start)}  ${text.split('\n').first}  ← '
      '注释只留给许可、构建指令和代码里看不出来的兼容或故障恢复约定：意图用命名和代码结构表达；'
      '故障恢复说明写在 catch / on 块的第一行；看不出来的兼容约定登记进本文件的 _allowedComments',
    );
  }
  return found;
}

List<_Span> _dartComments(String source) =>
    (_CommentScanner(source)..code(0, interpolation: false)).comments;

class _CommentScanner {
  _CommentScanner(this.source);

  final String source;
  final comments = <_Span>[];

  int code(int start, {required bool interpolation}) {
    var i = start;
    var depth = 0;
    while (i < source.length) {
      final char = source[i];
      if (source.startsWith('//', i)) {
        final newline = source.indexOf('\n', i);
        final end = newline == -1 ? source.length : newline;
        comments.add((start: i, end: end));
        i = end;
      } else if (source.startsWith('/*', i)) {
        var end = i + 2;
        var level = 1;
        while (end < source.length && level > 0) {
          if (source.startsWith('/*', end)) {
            level++;
            end += 2;
          } else if (source.startsWith('*/', end)) {
            level--;
            end += 2;
          } else {
            end++;
          }
        }
        comments.add((start: i, end: end));
        i = end;
      } else if (char == "'" || char == '"') {
        i = string(i, raw: _rawPrefixBefore(i));
      } else if (char == '{') {
        depth++;
        i++;
      } else if (char == '}') {
        if (interpolation && depth == 0) return i + 1;
        depth--;
        i++;
      } else {
        i++;
      }
    }
    return i;
  }

  int string(int start, {required bool raw}) {
    final quote = source[start];
    final close = source.startsWith(quote * 3, start) ? quote * 3 : quote;
    var i = start + close.length;
    while (i < source.length) {
      if (source.startsWith(close, i)) return i + close.length;
      if (!raw && source[i] == r'\') {
        i += 2;
      } else if (!raw && source.startsWith(r'${', i)) {
        i = code(i + 2, interpolation: true);
      } else {
        i++;
      }
    }
    return i;
  }

  bool _rawPrefixBefore(int quote) =>
      quote > 0 &&
      source[quote - 1] == 'r' &&
      (quote < 2 || !_identifierChar.hasMatch(source[quote - 2]));
}

String? _resolve(String from, String uri) {
  if (uri.startsWith(_package)) return 'lib/${uri.substring(_package.length)}';
  if (uri.contains(':')) return null;
  final parts = from.split('/')..removeLast();
  for (final segment in uri.split('/')) {
    if (segment == '..') {
      parts.removeLast();
    } else if (segment != '.') {
      parts.add(segment);
    }
  }
  return parts.join('/');
}

String _blankDeferredCalls(String body) {
  final chars = body.split('');
  for (final m in _deferredCall.allMatches(body)) {
    final close = _matching(body, m.end - 1, '(', ')');
    for (var i = m.end; i < close; i++) {
      if (chars[i] != '\n') chars[i] = ' ';
    }
  }
  return chars.join();
}

int _matching(String text, int open, String opening, String closing) {
  var depth = 0;
  for (var i = open; i < text.length; i++) {
    if (text[i] == opening) depth++;
    if (text[i] == closing && --depth == 0) return i;
  }
  return text.length;
}

String _stripComments(String source) => _blank(source, _dartComments(source));

String _blank(String source, List<_Span> spans) {
  final chars = source.split('');
  for (final span in spans) {
    for (var i = span.start; i < span.end; i++) {
      if (chars[i] != '\n') chars[i] = ' ';
    }
  }
  return chars.join();
}

int _lineOf(String text, int offset) =>
    '\n'.allMatches(text.substring(0, offset)).length + 1;

Map<String, String> _dartSources(List<String> roots) => {
  for (final root in roots)
    if (Directory(root).existsSync())
      for (final entity in Directory(root).listSync(recursive: true))
        if (entity is File &&
            entity.path.endsWith('.dart') &&
            !entity.path.endsWith('.g.dart') &&
            !entity.path.endsWith('.freezed.dart'))
          entity.path.replaceAll(r'\', '/'): entity.readAsStringSync(),
};

void main() {
  final sources = _dartSources(const ['lib']);
  final commentSources = _dartSources(_commentRoots);

  List<String> scan(List<String> Function(String, String) rule) => [
    for (final entry in sources.entries) ...rule(entry.key, entry.value),
  ];

  test('扫到了源码', () {
    expect(sources.length, greaterThan(300));
    expect(sources, contains(_clockFile));
    expect(
      commentSources.keys.where((path) => path.startsWith('test/')).length,
      greaterThan(100),
    );
    expect(commentSources, contains('test/project_rules_test.dart'));
  });

  test('功能之间只经公开出口引用', () {
    final found = scan(featureBoundaryViolations);
    expect(found, isEmpty, reason: '\n${found.join('\n')}');
  });

  test('时间从 clockProvider 取，不直接读系统时间', () {
    final found = scan(wallClockViolations);
    expect(found, isEmpty, reason: '\n${found.join('\n')}');
  });

  test('initState 里不同步用 context', () {
    final found = scan(initStateContextViolations);
    expect(found, isEmpty, reason: '\n${found.join('\n')}');
  });

  test('iOS 插件只走 Swift Package Manager，工程里没有 CocoaPods', () {
    final found = cocoaPodsTraces('ios');
    expect(
      found,
      isEmpty,
      reason:
          '\n${found.join('\n')}\n'
          '只支持 CocoaPods 的插件会让 Flutter 补回 Podfile：换一个带 Package.swift 的插件。',
    );
  });

  test('注释只留给许可、工具指令和故障恢复说明', () {
    final found = [
      for (final entry in commentSources.entries)
        ...commentViolations(entry.key, entry.value),
    ];
    expect(found, isEmpty, reason: '\n${found.join('\n')}');
  });

  group('规则抓得住反例', () {
    const tutor = 'lib/features/tutor/presentation/x_page.dart';

    test('引用别的功能的 presentation / data 报错，公开出口和 domain 不报', () {
      for (final bad in [
        "import '../../ask/presentation/ask_page.dart';",
        "import 'package:aiclass_pad/features/ask/data/ask_providers.dart';",
        "export '../../ask/presentation/ask_controller.dart' show x;",
      ]) {
        expect(
          featureBoundaryViolations(tutor, bad),
          hasLength(1),
          reason: bad,
        );
      }
      for (final ok in [
        "import '../../ask/ask.dart';",
        "import '../../ask/domain/ask_models.dart';",
        "import '../data/tutor_repository.dart';",
        "import '../../../shared/data/knowledge_catalog.dart';",
        "// import '../../ask/presentation/ask_page.dart';",
      ]) {
        expect(featureBoundaryViolations(tutor, ok), isEmpty, reason: ok);
      }
      expect(
        featureBoundaryViolations(
          'lib/app/router/app_router.dart',
          "import '../../features/ask/presentation/ask_page.dart';",
        ),
        isEmpty,
      );
    });

    test('直接读系统时间报错，clock.dart 和注释不报', () {
      final found = wallClockViolations(
        tutor,
        '\nfinal a = DateTime.now();\nfinal b = DateTime.timestamp();',
      );
      expect(found, hasLength(2));
      expect(found.first, contains('$tutor:2'));
      expect(found.first, contains('clockProvider'));
      expect(wallClockViolations(_clockFile, 'DateTime.now()'), isEmpty);
      expect(wallClockViolations(tutor, '// DateTime.now()'), isEmpty);
      expect(
        wallClockViolations(tutor, 'final s = Stopwatch()..start();'),
        isEmpty,
      );
    });

    test('initState 里同步用 context 报错，延后执行的回调和别的方法里不报', () {
      const bad = '''
  @override
  void initState() {
    super.initState();
    _title = context.l10n.title;
  }''';
      final found = initStateContextViolations(tutor, bad);
      expect(found, hasLength(1));
      expect(found.single, contains('$tutor:4'));
      expect(found.single, contains('didChangeDependencies'));
      for (final ok in [
        '''
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _scrollTo(context);
    });
    _controller.addListener(() => setState(() => _width = context.size));
  }''',
        '''
  void initState() {
    super.initState();
    unawaited(_load().then((_) => GoRouter.of(context).pop()));
  }''',
        '''
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reduceMotion = context.reduceMotion;
  }''',
      ]) {
        expect(initStateContextViolations(tutor, ok), isEmpty, reason: ok);
      }
    });

    test('Podfile 和工程里的 Pods 引用都报错', () {
      final dir = Directory.systemTemp.createTempSync('ios_rules');
      addTearDown(() => dir.deleteSync(recursive: true));
      expect(cocoaPodsTraces(dir.path), isEmpty);
      File('${dir.path}/Podfile').writeAsStringSync("platform :ios, '13.0'");
      File('${dir.path}/Flutter/Debug.xcconfig')
        ..createSync(recursive: true)
        ..writeAsStringSync(
          '#include? "Pods/Target Support Files/Pods-Runner/Pods-Runner.debug.xcconfig"',
        );
      expect(cocoaPodsTraces(dir.path), hasLength(2));
    });

    test('解释性注释报错，许可头、工具指令、生成文件、catch 块第一行和字符串里的 // 不报', () {
      const bad = r'''
// 讲题页的小工具
import 'dart:io';

/// 讲题页
class X {
  final int seconds = 1; // 秒
  /* 块注释 */
  void f() {
    // 先取数据
    g();
  }
}

extension on X {
  // 扩展的第一行不算故障恢复
}
''';
      final found = commentViolations(tutor, bad);
      expect(found, hasLength(6));
      expect(found.first, startsWith('$tutor:1  // 讲题页的小工具'));
      expect(found.first, contains('catch / on 块的第一行'));
      const ok = r'''
// Copyright 2026 AIClass. Licensed under MIT.
// ignore_for_file: avoid_print
import 'dart:io';

final url = 'https://example.com/a//b';
final pattern = r'^//\s*';
final nested = "${'/* 不是注释 */'}";
final multi = """
// 字符串里的一行
""";

Future<void> f() async {
  try {
    await g();
  } on SocketException {
    // 断网时等下次同步再发。
  } on FormatException catch (error) {
    // 两行的
    // 恢复说明。
  } catch (_) {
    // 别的错误也不打断学生。
  }
  // ignore: unawaited_futures
  h();
}
''';
      expect(commentViolations(tutor, ok), isEmpty);
      expect(
        commentViolations(
          tutor,
          '// GENERATED FILE. DO NOT EDIT.\n/// 生成的说明\nconst a = 1;',
        ),
        isEmpty,
      );
    });

    test('看不出来的兼容约定登记后才放行', () {
      const source = 'final legacy = true; // 旧版网关还会发这个字段\n';
      expect(commentViolations(tutor, source), hasLength(1));
      expect(
        commentViolations(
          tutor,
          source,
          allowed: {
            tutor: {'// 旧版网关还会发这个字段'},
          },
        ),
        isEmpty,
      );
    });

    test('跨行字符串和插值里的 // 不当注释，_stripComments 只去掉真注释', () {
      const source = r'''
final a = '//';
final b = "x${c ? '//' : "/*"}y"; // 真注释
final d = r'\'; // 第二个
''';
      expect(_dartComments(source), hasLength(2));
      expect(_stripComments(source), contains("'//'"));
      expect(_stripComments(source), isNot(contains('真注释')));
    });
  });
}
