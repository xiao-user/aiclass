import 'enums.dart';

/// 教材目录的两个系列：人教版旧版、人教版 2022 课标修订系列（2024 年起的新版）。
/// 两个系列的章节不一样，学生对照手里的书选。[id] 是数据文件里的 `edition`，埋点也用它。
enum TextbookVersion {
  legacy('pep-legacy'),
  revised('pep-2024');

  const TextbookVersion(this.id);

  final String id;
}

/// 一节：编号（"3.1"）、标题，和这一节可能涉及的章级知识点（候选归属，没有教研批准）。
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

/// 一章：章号、标题、本章各节涉及的知识点的并集，和它的每一节。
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

/// 一册书（例如七年级上册）。
class TextbookVolume {
  const TextbookVolume({
    required this.grade,
    required this.upper,
    required this.verified,
    this.chapters = const <TextbookChapter>[],
  });

  /// 文件里的 `grade` 不认识时返回 null：这一册不显示，不影响别的册。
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

  /// 上册（true）还是下册。
  final bool upper;

  /// 这一册的章号、节号、标题有没有对照过出版社的目录。false 是来自第三方目录、没有核对。
  final bool verified;
  final List<TextbookChapter> chapters;

  /// 给埋点用：`grade7a`（七年级上册）、`grade9b`（九年级下册）。
  String get code => '${grade.name}${upper ? 'a' : 'b'}';
}

/// 一个系列的目录（一个数据文件）：六册。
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

  /// 六册的目录全部核对过（现在不是）。
  final bool verified;

  /// 教研批准了章节和知识点的对应（现在没有）。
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
