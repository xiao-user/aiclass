import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/textbook.dart';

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

  TextbookBook? book(TextbookVersion version) => _books[version];
}

final textbookCatalogProvider = FutureProvider<TextbookCatalog>(
  (ref) => TextbookCatalog.load(rootBundle),
);
