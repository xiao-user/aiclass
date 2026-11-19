import 'dart:convert';
import 'dart:io';

import 'package:aiclass_pad/core/utils/clock.dart';
import 'package:aiclass_pad/shared/data/knowledge_catalog.dart';
import 'package:aiclass_pad/shared/demo/demo_content.dart';
import 'package:aiclass_pad/shared/domain/knowledge_point.dart';

class FakeClock extends Clock {
  FakeClock(this.value);

  DateTime value;

  @override
  DateTime now() => value;

  void advance(Duration duration) => value = value.add(duration);
}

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
