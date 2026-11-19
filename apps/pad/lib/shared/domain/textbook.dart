import 'enums.dart';

enum TextbookVersion {
  legacy('pep-legacy'),
  revised('pep-2024');

  const TextbookVersion(this.id);

  final String id;
}

class TextbookSection {
  const TextbookSection({
    required this.no,
    required this.name,
    this.kpIds = const <String>[],
  });

  factory TextbookSection.fromJson(Map<String, dynamic> json) =>
      TextbookSection(
        no: '${json['no']}',
        name: json['name'] as String,
        kpIds: _strings(json['kp']),
      );

  final String no;
  final String name;
  final List<String> kpIds;
}

class TextbookChapter {
  const TextbookChapter({
    required this.no,
    required this.name,
    this.kpIds = const <String>[],
    this.sections = const <TextbookSection>[],
  });

  factory TextbookChapter.fromJson(Map<String, dynamic> json) =>
      TextbookChapter(
        no: (json['no'] as num).toInt(),
        name: json['name'] as String,
        kpIds: _strings(json['kp']),
        sections: [
          for (final s in (json['sections'] as List<dynamic>? ?? const []))
            TextbookSection.fromJson(s as Map<String, dynamic>),
        ],
      );

  final int no;
  final String name;
  final List<String> kpIds;
  final List<TextbookSection> sections;
}

class TextbookVolume {
  const TextbookVolume({
    required this.grade,
    required this.upper,
    required this.verified,
    this.chapters = const <TextbookChapter>[],
  });

  static TextbookVolume? fromJson(Map<String, dynamic> json) {
    final grade = Grade.values.asNameMap()[json['grade']];
    if (grade == null) return null;
    return TextbookVolume(
      grade: grade,
      upper: json['term'] != 'b',
      verified: json['verified'] == true,
      chapters: [
        for (final c in (json['chapters'] as List<dynamic>? ?? const []))
          TextbookChapter.fromJson(c as Map<String, dynamic>),
      ],
    );
  }

  final Grade grade;

  final bool upper;

  final bool verified;
  final List<TextbookChapter> chapters;

  String get code => '${grade.name}${upper ? 'a' : 'b'}';
}

class TextbookBook {
  const TextbookBook({
    required this.version,
    required this.verified,
    required this.mappingVerified,
    required this.volumes,
  });

  factory TextbookBook.fromJson(
    TextbookVersion version,
    Map<String, dynamic> json,
  ) => TextbookBook(
    version: version,
    verified: json['verified'] == true,
    mappingVerified: json['mappingVerified'] == true,
    volumes: [
      for (final v in (json['volumes'] as List<dynamic>? ?? const []))
        ?TextbookVolume.fromJson(v as Map<String, dynamic>),
    ],
  );

  final TextbookVersion version;

  final bool verified;

  final bool mappingVerified;
  final List<TextbookVolume> volumes;

  TextbookVolume? volume(Grade grade, {required bool upper}) {
    for (final v in volumes) {
      if (v.grade == grade && v.upper == upper) return v;
    }
    return null;
  }
}

List<String> _strings(Object? value) =>
    value == null ? const <String>[] : (value as List<dynamic>).cast<String>();
