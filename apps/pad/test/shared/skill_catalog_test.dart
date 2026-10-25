import 'dart:convert';
import 'dart:io';

import 'package:aiclass_pad/shared/data/skill_catalog.dart';
import 'package:aiclass_pad/shared/domain/skill.dart';
import 'package:flutter_test/flutter_test.dart';

/// 细分知识点的数据文件（assets/data/skill_graph.json）的完整性。
/// 约束写在 docs/product/features/knowledge-graph.md 的"数据"一节。
void main() {
  final kpJson = jsonDecode(
    File('assets/data/knowledge_points.json').readAsStringSync(),
  ) as Map<String, dynamic>;
  // 文件里的顺序就是教材顺序
  final kpIds = [
    for (final p in kpJson['points'] as List<dynamic>)
      (p as Map<String, dynamic>)['id'] as String,
  ];
  final kpOrder = {for (var i = 0; i < kpIds.length; i++) kpIds[i]: i};
  final catalog = SkillCatalog.parse(
    File('assets/data/skill_graph.json').readAsStringSync(),
  );
  final slug = RegExp(r'^[a-z][a-z0-9]*(-[a-z0-9]+)*$');

  test('每个章级知识点下有 5～15 个细分知识点，并按教材顺序排在一起', () {
    for (final id in kpIds) {
      final count = catalog.ofKp(id).length;
      expect(count, inInclusiveRange(5, 15), reason: id);
    }
    expect(catalog.all.length, greaterThanOrEqualTo(250));
    // 同一个章级知识点的技能在文件里是连续的，章级知识点的顺序和目录一致
    var last = -1;
    for (final skill in catalog.all) {
      final now = kpOrder[skill.kpId]!;
      expect(now, greaterThanOrEqualTo(last), reason: skill.id);
      last = now;
    }
  });

  test('id 唯一，格式是 <章级知识点>.<英文名>，所属的章级知识点存在', () {
    final ids = <String>{};
    for (final s in catalog.all) {
      expect(ids.add(s.id), isTrue, reason: '重复的 id ${s.id}');
      expect(kpOrder.containsKey(s.kpId), isTrue, reason: s.id);
      expect(s.id.startsWith('${s.kpId}.'), isTrue, reason: s.id);
      expect(
        slug.hasMatch(s.id.substring(s.kpId.length + 1)),
        isTrue,
        reason: s.id,
      );
    }
  });

  test('文字长度在限制内：名称 ≤ 14 字，说明 ≤ 60 字，易错 1～3 条，例子 1～2 条', () {
    for (final s in catalog.all) {
      expect(s.name.runes.length, inInclusiveRange(1, 14), reason: s.id);
      expect(s.definition.runes.length, inInclusiveRange(1, 60), reason: s.id);
      expect(s.pitfalls.length, inInclusiveRange(1, 3), reason: s.id);
      expect(s.examples.length, inInclusiveRange(1, 2), reason: s.id);
      // 同一个章级知识点里不重名
      final sameKp = catalog.ofKp(s.kpId).where((o) => o.name == s.name);
      expect(sameKp.length, 1, reason: '${s.id} 重名');
    }
  });

  test('例子里不出现答案的字样（答案只在作答之后才给）', () {
    final markers = RegExp(r'答案|故选|解得|正确选项|最终结果');
    for (final s in catalog.all) {
      for (final text in [...s.examples, ...s.pitfalls, s.definition]) {
        expect(markers.hasMatch(text), isFalse, reason: '${s.id}: $text');
      }
    }
  });

  test('先学和易混指向的 id 都存在，不指向自己、不重复，两个列表互不重叠', () {
    for (final s in catalog.all) {
      for (final list in [s.requires, s.confusedWith]) {
        expect(list.toSet().length, list.length, reason: '${s.id} 有重复');
        for (final id in list) {
          expect(catalog.byId(id), isNotNull, reason: '${s.id} → $id 不存在');
          expect(id, isNot(s.id), reason: '${s.id} 指向自己');
        }
      }
      expect(
        s.requires.toSet().intersection(s.confusedWith.toSet()),
        isEmpty,
        reason: s.id,
      );
    }
  });

  test('先学关系没有环', () {
    final state = <String, int>{}; // 1 = 正在走，2 = 走完
    void visit(String id, List<String> path) {
      if (state[id] == 2) return;
      expect(state[id], isNull, reason: '有环：${[...path, id].join(' → ')}');
      state[id] = 1;
      for (final r in catalog.byId(id)!.requires) {
        visit(r, [...path, id]);
      }
      state[id] = 2;
    }

    for (final s in catalog.all) {
      visit(s.id, const []);
    }
  });

  test('先学不指向教材顺序更晚的章级知识点', () {
    for (final s in catalog.all) {
      for (final r in s.requires) {
        final target = catalog.byId(r)!;
        expect(
          kpOrder[target.kpId]!,
          lessThanOrEqualTo(kpOrder[s.kpId]!),
          reason: '${s.id} 先学 $r',
        );
      }
    }
  });

  test('先学里没有可以由别的先学推出来的冗余边', () {
    final closure = <String, Set<String>>{};
    Set<String> reach(String id) => closure.putIfAbsent(id, () {
      final out = <String>{};
      for (final r in catalog.byId(id)!.requires) {
        out
          ..add(r)
          ..addAll(reach(r));
      }
      return out;
    });

    for (final Skill s in catalog.all) {
      for (final r in s.requires) {
        final others = s.requires.where((o) => o != r);
        expect(
          others.any((o) => reach(o).contains(r)),
          isFalse,
          reason: '${s.id} → $r 可以由别的先学推出来',
        );
      }
    }
  });

  group('章级图的先学关系和细则的先学关系对得上', () {
    final prerequisites = {
      for (final p
          in (kpJson['points'] as List<dynamic>).cast<Map<String, dynamic>>())
        p['id'] as String: [
          ...((p['prerequisiteIds'] as List<dynamic>?) ?? const [])
              .cast<String>(),
        ],
    };

    /// 章级点 [id] 往回能追到的所有章级点（直接的和传递的前置）。
    Set<String> ancestors(String id) {
      final out = <String>{};
      final stack = [...prerequisites[id]!];
      while (stack.isNotEmpty) {
        final next = stack.removeLast();
        if (out.add(next)) stack.addAll(prerequisites[next]!);
      }
      return out;
    }

    test('章级点的先学都存在、不指向自己、不重复，并且都在教材顺序更靠前的章（所以没有环）', () {
      for (final entry in prerequisites.entries) {
        expect(
          entry.value.toSet().length,
          entry.value.length,
          reason: '${entry.key} 有重复',
        );
        for (final pre in entry.value) {
          expect(
            kpOrder.containsKey(pre),
            isTrue,
            reason: '${entry.key} ← $pre 不存在',
          );
          expect(
            kpOrder[pre]!,
            lessThan(kpOrder[entry.key]!),
            reason: '${entry.key} ← $pre 不在更靠前的章',
          );
        }
      }
    });

    test('细则之间每一对跨章的先学关系，章级图里都连得通（直接的边或者传递过去）', () {
      var crossing = 0;
      for (final skill in catalog.all) {
        for (final required in skill.requires) {
          final from = catalog.byId(required)!.kpId;
          if (from == skill.kpId) continue;
          crossing++;
          expect(
            ancestors(skill.kpId),
            contains(from),
            reason: '${skill.id} 先学 $required：章级图里 $from 到 ${skill.kpId} 连不通',
          );
        }
      }
      expect(crossing, greaterThan(50), reason: '跨章的先学关系应该有几十条，别是数据读空了');
    });
  });

  test('学完之后能接着学的章：别的章的细则里有把这一章的细则当先学的，按目录里第一次出现的先后', () {
    expect(catalog.successorKps('m7a-rational'), [
      'm7a-rational-ops',
      'm7b-coordinate',
      'm7b-inequality',
    ]);
    expect(catalog.successorKps('m9a-quadratic-eq'), [
      'm9a-quadratic-function',
    ]);
    expect(catalog.successorKps('m7b-parallel-lines'), hasLength(6));
    expect(catalog.successorKps('m9b-projection'), isEmpty);
    var withSuccessors = 0;
    for (final id in kpIds) {
      // 独立算一遍：哪些别的章里有细则先学了这一章的细则
      final expected = {
        for (final s in catalog.all)
          if (s.kpId != id &&
              s.requires.any((r) => catalog.byId(r)?.kpId == id))
            s.kpId,
      };
      final actual = catalog.successorKps(id);
      expect(actual.toSet(), expected, reason: id);
      expect(actual.length, expected.length, reason: '$id 有重复');
      expect(actual, isNot(contains(id)), reason: '不含自己');
      if (actual.isNotEmpty) withSuccessors++;
      // 目录里的先后：按每一章第一个把它当先学的细则在文件里的位置
      final firstSeen = [
        for (final kp in actual)
          catalog.all.indexWhere(
            (s) =>
                s.kpId == kp &&
                s.requires.any((r) => catalog.byId(r)?.kpId == id),
          ),
      ];
      expect([...firstSeen]..sort(), firstSeen, reason: '$id 的顺序');
    }
    expect(withSuccessors, greaterThan(15));
  });

  test('易混两个方向都查得到', () {
    var checked = 0;
    for (final s in catalog.all) {
      for (final other in s.confusedWith) {
        expect(catalog.confusedWith(s.id), contains(other));
        expect(catalog.confusedWith(other), contains(s.id));
        checked++;
      }
    }
    expect(checked, greaterThan(10));
  });
}
