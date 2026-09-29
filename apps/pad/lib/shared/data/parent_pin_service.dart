import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/secure_store.dart';

/// 家长 PIN：只保存"随机盐 + SHA-256 摘要"，不保存明文。
class ParentPinService {
  ParentPinService(this._store, {Random? random})
    : _random = random ?? Random.secure();

  final SecureStore _store;
  final Random _random;

  Future<bool> hasPin() async =>
      await _store.read(SecureKeys.parentPin) != null;

  Future<void> setPin(String pin) async {
    final salt = base64Url.encode(
      List<int>.generate(16, (_) => _random.nextInt(256)),
    );
    await _store.write(SecureKeys.parentPin, '$salt:${_hash(salt, pin)}');
  }

  Future<bool> verify(String pin) async {
    final stored = await _store.read(SecureKeys.parentPin);
    if (stored == null) return false;
    final separator = stored.indexOf(':');
    if (separator <= 0) return false;
    final salt = stored.substring(0, separator);
    return stored.substring(separator + 1) == _hash(salt, pin);
  }

  Future<void> clear() => _store.delete(SecureKeys.parentPin);

  static String _hash(String salt, String pin) =>
      sha256.convert(utf8.encode('$salt$pin')).toString();
}

final parentPinServiceProvider = Provider<ParentPinService>(
  (ref) => ParentPinService(ref.watch(secureStoreProvider)),
);
