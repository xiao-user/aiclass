import 'dart:io';
import 'dart:typed_data';

import 'package:aiclass_pad/shared/data/problem_image_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  test('delete 只删自己存的图：缓存、绝对路径、上级目录都不动；文件不在也不报错', () async {
    final dir = await Directory.systemTemp.createTemp('image-store-');
    addTearDown(() => dir.delete(recursive: true));
    final store = ProblemImageStore(() async => dir);
    final saved = await store.save(Uint8List.fromList([1, 2, 3]));
    final cached = await store.saveCached(
      'bank-1.jpg',
      Uint8List.fromList([4]),
    );
    final outside = File(p.join(dir.path, 'outside.txt'))
      ..writeAsStringSync('x');

    for (final path in [
      '../outside.txt',
      'problems/../outside.txt',
      outside.path,
      cached,
      'problems',
    ]) {
      await store.delete(path);
    }
    expect(outside.existsSync(), isTrue, reason: '不在 problems/ 这一层的不删');
    expect((await store.resolve(cached)).existsSync(), isTrue);
    expect((await store.resolve(saved)).existsSync(), isTrue);

    await store.delete(saved);
    expect((await store.resolve(saved)).existsSync(), isFalse);
    await store.delete(saved);
  });
}
