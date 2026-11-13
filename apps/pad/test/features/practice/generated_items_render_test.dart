import 'dart:convert';
import 'dart:io';

import 'package:aiclass_pad/design_system/design_system.dart';
import 'package:aiclass_pad/design_system/widgets/rich_text_parser.dart';
import 'package:flutter_math_fork/flutter_math.dart';
import 'package:flutter_test/flutter_test.dart';

/// 网关出题模板写出的公式，客户端都要能解析（docs/tech/ai-item-generation.md 3.2 的 L2）。
///
/// `test/fixtures/generated_items_preview.jsonl` 是网关按每个模板前 10 个种子排好的题
/// （`python -m aigateway.practice.generation preview`），网关那边有测试守着它和模板同步。
void main() {
  final rows = File('test/fixtures/generated_items_preview.jsonl')
      .readAsLinesSync()
      .where((l) => l.trim().isNotEmpty)
      .map((l) => jsonDecode(l) as Map<String, dynamic>)
      .toList();

  test('the preview covers every template', () {
    final templates = {for (final r in rows) r['template']};
    expect(templates.length, greaterThanOrEqualTo(16));
  });

  test('every formula in stems, options and solutions parses', () {
    final failures = <String>[];
    for (final row in rows) {
      final texts = <String>[
        row['stem'] as String,
        row['analysis'] as String,
        for (final o in row['options'] as List<dynamic>)
          (o as Map<String, dynamic>)['text'] as String,
        if ((row['answer'] as Map<String, dynamic>)['kind'] != 'choice')
          '\$${(row['answer'] as Map<String, dynamic>)['value']}\$',
      ];
      for (final text in texts) {
        for (final segment in parseRichText(text)) {
          if (segment is PendingMathSegment) {
            failures.add('${row['template']}: unclosed formula in $text');
          }
          if (segment is MathSegment) {
            final error = Math.tex(MathText.compatible(segment.latex))
                .parseError;
            if (error != null) {
              failures.add('${row['template']}: ${segment.latex} → $error');
            }
          }
        }
      }
    }
    expect(failures, isEmpty);
  });
}
