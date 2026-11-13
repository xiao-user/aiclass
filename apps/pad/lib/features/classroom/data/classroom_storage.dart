import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:classroom_protocol/classroom_protocol.dart' as cp;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../core/storage/secure_store.dart';

/// 课堂在平板上存的东西：安装 ID 和每块大屏的绑定密钥（钥匙串），
/// 正在上的那节课的协议状态（发件箱、已做过的揭晓，App 被杀掉再打开还在），课上的配图。
abstract interface class ClassroomStorage {
  Future<String> installId(Random random);
  Future<String?> bindingKey(String fingerprint);
  Future<void> saveBindingKey(String fingerprint, String key);
  Future<void> forgetBindingKey(String fingerprint);
  Future<Map<String, Object?>?> loadSession();
  Future<void> saveSession(Map<String, Object?> json);
  Future<void> clearSession();

  /// 存一张中枢上的图（地址 `/files/<sha256>.<扩展名>`），返回本机路径。
  Future<String?> saveFile(String url, Uint8List bytes);
}

final class FileClassroomStorage implements ClassroomStorage {
  FileClassroomStorage(this._secure);

  final SecureStore _secure;
  static const _installKey = 'classroom_install_id';
  static String _bindingKey(String fingerprint) =>
      'classroom_binding_$fingerprint';

  Future<Directory> _dir() async {
    final dir = Directory(
      p.join((await getApplicationSupportDirectory()).path, 'classroom'),
    );
    return dir.create(recursive: true);
  }

  @override
  Future<String> installId(Random random) async {
    final existing = await _secure.read(_installKey);
    if (existing != null) return existing;
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    final id =
        '${hex.substring(0, 8)}-${hex.substring(8, 12)}-${hex.substring(12, 16)}-'
        '${hex.substring(16, 20)}-${hex.substring(20)}';
    await _secure.write(_installKey, id);
    return id;
  }

  @override
  Future<String?> bindingKey(String fingerprint) =>
      _secure.read(_bindingKey(fingerprint));

  @override
  Future<void> saveBindingKey(String fingerprint, String key) =>
      _secure.write(_bindingKey(fingerprint), key);

  @override
  Future<void> forgetBindingKey(String fingerprint) =>
      _secure.delete(_bindingKey(fingerprint));

  Future<File> _sessionFile() async =>
      File(p.join((await _dir()).path, 'session.json'));

  @override
  Future<Map<String, Object?>?> loadSession() async {
    final file = await _sessionFile();
    if (!file.existsSync()) return null;
    try {
      return jsonDecode(await file.readAsString()) as Map<String, Object?>;
    } on FormatException {
      return null;
    }
  }

  @override
  Future<void> saveSession(Map<String, Object?> json) async {
    final file = await _sessionFile();
    final temp = File('${file.path}.tmp');
    await temp.writeAsString(jsonEncode(json), flush: true);
    await temp.rename(file.path);
  }

  @override
  Future<void> clearSession() async {
    final file = await _sessionFile();
    if (file.existsSync()) await file.delete();
  }

  @override
  Future<String?> saveFile(String url, Uint8List bytes) async {
    final name = RegExp(r'^/files/([0-9a-f]{64}\.(?:png|jpg|webp))$')
        .firstMatch(url)
        ?.group(1);
    if (name == null) return null;
    final dir = Directory(p.join((await _dir()).path, 'files'));
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, name));
    if (!file.existsSync()) await file.writeAsBytes(bytes, flush: true);
    return file.path;
  }
}

/// 测试用：全在内存里。
final class InMemoryClassroomStorage implements ClassroomStorage {
  final Map<String, String> keys = {};
  Map<String, Object?>? session;
  String? id;

  @override
  Future<String> installId(Random random) async =>
      id ??= 'a1b2c3d4-e5f6-4a7b-8c9d-0e1f2a3b4c5d';

  @override
  Future<String?> bindingKey(String fingerprint) async => keys[fingerprint];

  @override
  Future<void> saveBindingKey(String fingerprint, String key) async =>
      keys[fingerprint] = key;

  @override
  Future<void> forgetBindingKey(String fingerprint) async =>
      keys.remove(fingerprint);

  @override
  Future<Map<String, Object?>?> loadSession() async => session;

  @override
  Future<void> saveSession(Map<String, Object?> json) async => session = json;

  @override
  Future<void> clearSession() async => session = null;

  @override
  Future<String?> saveFile(String url, Uint8List bytes) async => null;
}

final classroomStorageProvider = Provider<ClassroomStorage>(
  (ref) => FileClassroomStorage(ref.watch(secureStoreProvider)),
);

/// 怎么连大屏：真的是 [cp.HubConnection]（wss + 证书指纹）；widget 测试换成内存里的假中枢。
typedef HubConnector = cp.HubLink Function(cp.JoinLink link);

final hubConnectorProvider = Provider<HubConnector>(
  (ref) => cp.HubConnection.new,
);
