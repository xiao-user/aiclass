import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../core/utils/ids.dart';

/// 题目图片保存在 App 文档目录下，数据库里只存**相对路径**。
///
/// iOS 升级 App 后沙盒的绝对路径会变，存绝对路径会导致图片"丢失"。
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

  /// 题库配图按文件名缓存：同一张图不重复下载，也不会越存越多。
  /// [key] 是网关给的图片文件名（如 `cmm-10301.jpg`）。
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

  /// 删除 [save] 存下的一张图（`problems/<id>.jpg`）：错题删除、移除附图时调用，免得留下无主文件。
  /// 只认这一层的文件：题库配图缓存、绝对路径、上级目录一律不动；文件不在或清不掉都不报错
  /// （留着的下次「清除学习数据」会整个目录删掉）。
  Future<void> delete(String relativePath) async {
    final normalized = p.normalize(relativePath);
    if (p.isAbsolute(normalized) || p.dirname(normalized) != folder) return;
    final file = File(p.join((await _documentsDirectory()).path, normalized));
    try {
      if (file.existsSync()) await file.delete();
    } on FileSystemException {
      // 清不掉就留着
    }
  }

  /// 清除学习数据时一并删除题目图片，避免留下无主文件。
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
