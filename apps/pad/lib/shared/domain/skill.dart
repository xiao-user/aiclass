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

  final String id;

  final String kpId;
  final String name;

  final String definition;

  final bool practice;

  final List<String> pitfalls;

  final List<String> examples;

  final List<String> requires;

  final List<String> confusedWith;
}

List<String> _strings(Object? value) =>
    value == null ? const <String>[] : (value as List<dynamic>).cast<String>();
