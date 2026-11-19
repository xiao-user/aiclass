import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/utils/ids.dart';

class ProblemImageStore {
  ProblemImageStore(this._documentsDirectory);

  final Future<Directory> Function() _documentsDirectory;

  static const folder = 'problems';

  Future<String> save(Uint8List bytes) async {
    final relative = p.join(folder, '${newId()}.jpg');
    final file = File(p.join((await _documentsDirectory()).path, relative));
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return relative;
  }

  Future<String?> cached(String key) async {
    final relative = _cachePath(key);
    final file = File(p.join((await _documentsDirectory()).path, relative));
    return file.existsSync() ? relative : null;
  }

  Future<String> saveCached(String key, Uint8List bytes) async {
    final relative = _cachePath(key);
    final file = File(p.join((await _documentsDirectory()).path, relative));
    await file.parent.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    return relative;
  }

  static String _cachePath(String key) =>
      p.join(folder, 'cache', key.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_'));

  Future<File> resolve(String relativePath) async =>
      File(p.join((await _documentsDirectory()).path, relativePath));

  Future<void> delete(String relativePath) async {
    final normalized = p.normalize(relativePath);
    if (p.isAbsolute(normalized) || p.dirname(normalized) != folder) return;
    final file = File(p.join((await _documentsDirectory()).path, normalized));
    try {
      if (file.existsSync()) await file.delete();
    } on FileSystemException {
      // The image can be cleaned up on a later pass.
    }
  }

  Future<void> deleteAll() async {
    final dir = Directory(p.join((await _documentsDirectory()).path, folder));
    if (dir.existsSync()) await dir.delete(recursive: true);
  }
}

final documentsDirectoryProvider = FutureProvider<Directory>(
  (ref) => getApplicationDocumentsDirectory(),
);

final problemImageStoreProvider = Provider<ProblemImageStore>(
  (ref) => ProblemImageStore(() => ref.read(documentsDirectoryProvider.future)),
);
