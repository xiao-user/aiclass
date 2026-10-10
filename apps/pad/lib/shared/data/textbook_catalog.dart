import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/textbook.dart';

/// 内置的教材目录（人教版旧版和 2022 课标修订系列，七～九年级六册）。
///
/// 随包发布，只读。目录是整理的草稿：章节编号和标题没有全部对照过出版社的目录，章节和
/// 知识点的对应没有教研批准；数据文件和核对情况见 docs/tech/textbook-catalog.md。
class TextbookCatalog {
  TextbookCatalog(Iterable<TextbookBook> books)
    : _books = {for (final b in books) b.version: b};

  final Map<TextbookVersion, TextbookBook> _books;

  static const assetPaths = <TextbookVersion, String>{
    TextbookVersion.legacy: 'assets/data/textbooks/pep-legacy.json',
    TextbookVersion.revised: 'assets/data/textbooks/pep-2024.json',
  };

  static TextbookCatalog parse(Map<TextbookVersion, String> raw) =>
      TextbookCatalog([
        for (final entry in raw.entries)
          TextbookBook.fromJson(
            entry.key,
            jsonDecode(entry.value) as Map<String, dynamic>,
          ),
      ]);

  static Future<TextbookCatalog> load(AssetBundle bundle) async => parse({
    for (final entry in assetPaths.entries)
      entry.key: await bundle.loadString(entry.value),
  });

  /// 某个系列的目录；没有这个数据文件时返回 null。
  TextbookBook? book(TextbookVersion version) => _books[version];
}

final textbookCatalogProvider = FutureProvider<TextbookCatalog>(
  (ref) => TextbookCatalog.load(rootBundle),
);
