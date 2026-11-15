/// 细分知识点：章级知识点下面更具体的一个知识点，例如"去括号"。
///
/// 数据在 `assets/data/skill_graph.json`，字段和约束见 docs/product/features/knowledge-graph.md 的"数据"一节。
/// 它只是信息：学情、推题仍然按章级知识点（[KnowledgePoint]）。
class Skill {
  const Skill({
    required this.id,
    required this.kpId,
    required this.name,
    this.definition = '',
    this.practice = true,
    this.pitfalls = const <String>[],
    this.examples = const <String>[],
    this.requires = const <String>[],
    this.confusedWith = const <String>[],
  });

  factory Skill.fromJson(Map<String, dynamic> json) => Skill(
    id: json['id'] as String,
    kpId: json['kp'] as String,
    name: json['name'] as String,
    definition: json['definition'] as String? ?? '',
    practice: json['practice'] as bool? ?? true,
    pitfalls: _strings(json['pitfalls']),
    examples: _strings(json['examples']),
    requires: _strings(json['requires']),
    confusedWith: _strings(json['confusedWith']),
  );

  /// `<章级知识点 id>.<英文名>`，发布后不改。
  final String id;

  /// 所属的章级知识点。
  final String kpId;
  final String name;

  /// 一句话说明，"能……"。数学之外的科目来自教材目录，没有说明（空字符串）。
  final String definition;

  /// 能不能出题练习。教材目录里写作、口语交际、项目这类栏目只显示、不出题（`false`）；数学的细则都是 `true`。
  final bool practice;

  /// 常见易错。
  final List<String> pitfalls;

  /// 例子：只写题型，不写答案。
  final List<String> examples;

  /// 先学哪些（直接前置，可以在别的章级知识点里）。
  final List<String> requires;

  /// 容易和哪些混淆。两个互相混淆时只写在一边，查全请用 `SkillCatalog.confusedWith`。
  final List<String> confusedWith;
}

List<String> _strings(Object? value) =>
    value == null ? const <String>[] : (value as List<dynamic>).cast<String>();
