import 'dart:convert';
import 'dart:io';

import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/shared/data/knowledge_catalog.dart';
import 'package:aiclass_pad/shared/demo/demo_content.dart';
import 'package:aiclass_pad/shared/domain/knowledge_point.dart';

/// 可以手动拨动的时钟。
class FakeClock extends Clock {
  FakeClock(this.value);

  DateTime value;

  @override
  DateTime now() => value;

  void advance(Duration duration) => value = value.add(duration);
}

/// 直接从文件读取示例脚本（测试时工作目录是工程根目录）。
DemoContent loadDemoContent() {
  final json = jsonDecode(
    File('assets/data/demo_tutor_scripts.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  return DemoContent(
    (json['problems'] as List<dynamic>)
        .cast<Map<String, dynamic>>()
        .map(DemoProblem.fromJson)
        .toList(),
  );
}

/// 直接从文件读取内置的知识点目录。
KnowledgeCatalog loadKnowledgeCatalog() {
  final json = jsonDecode(
    File(KnowledgeCatalog.assetPath).readAsStringSync(),
  ) as Map<String, dynamic>;
  return KnowledgeCatalog(
    (json['points'] as List<dynamic>).cast<Map<String, dynamic>>().map(
      KnowledgePoint.fromJson,
    ),
  );
}
