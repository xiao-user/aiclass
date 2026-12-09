import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final makefile = File('Makefile').readAsStringSync();
  final config = File('lib/core/config/app_config.dart').readAsStringSync();
  final buildInfo = RegExp(
    r'^BUILD_INFO = (.*)$',
    multiLine: true,
  ).firstMatch(makefile)?.group(1);

  test('Makefile 传进来的构建信息，App 都读得到', () {
    expect(buildInfo, isNotNull);
    final names = RegExp(r'--dart-define=(\w+)=')
        .allMatches(buildInfo!)
        .map((match) => match.group(1)!)
        .toList();

    expect(names, containsAll(['APP_VERSION', 'BUILD_NUMBER', 'GIT_SHA']));
    for (final name in names) {
      expect(
        RegExp("fromEnvironment\\(\\s*'$name'").hasMatch(config),
        isTrue,
        reason: 'app_config.dart 没读 $name',
      );
    }
  });

  test('跑起来和编真机包都带构建信息', () {
    for (final target in ['run', 'run-remote', 'build-ios']) {
      final recipe = RegExp(
        '^$target:.*\\n\\t(.*)\$',
        multiLine: true,
      ).firstMatch(makefile)?.group(1);
      expect(recipe, contains(r'$(BUILD_INFO)'), reason: target);
    }
  });
}
