import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _package = 'package:aiclass_pad/';
const _clockFile = 'lib/core/utils/clock.dart';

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

Map<String, String> _libSources() => {
  for (final entity in Directory('lib').listSync(recursive: true))
    if (entity is File &&
        entity.path.endsWith('.dart') &&
        !entity.path.endsWith('.g.dart') &&
        !entity.path.endsWith('.freezed.dart'))
      entity.path.replaceAll(r'\', '/'): entity.readAsStringSync(),
};

void main() {
  final sources = _libSources();

  List<String> scan(List<String> Function(String, String) rule) => [
    for (final entry in sources.entries) ...rule(entry.key, entry.value),
  ];

  test('扫到了源码', () {
    expect(sources.length, greaterThan(300));
    expect(sources, contains(_clockFile));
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
  });
}
