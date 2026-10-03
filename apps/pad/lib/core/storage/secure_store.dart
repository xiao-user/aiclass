import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 敏感数据存储（登录令牌、家长 PIN 摘要）。iOS 用钥匙串，安卓用 Keystore。
abstract interface class SecureStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

abstract final class SecureKeys {
  static const accessToken = 'access_token';
  static const parentPin = 'parent_pin';

  /// 开发者在设置页里改过的网关地址和令牌（没改过就没有这两项）。
  static const gatewayUrl = 'gateway_url';
  static const gatewayToken = 'gateway_token';
}

class PlatformSecureStore implements SecureStore {
  const PlatformSecureStore();

  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// 测试和不支持安全存储的平台使用。
class InMemorySecureStore implements SecureStore {
  final Map<String, String> _values = {};

  @override
  Future<String?> read(String key) async => _values[key];

  @override
  Future<void> write(String key, String value) async => _values[key] = value;

  @override
  Future<void> delete(String key) async => _values.remove(key);
}

final secureStoreProvider = Provider<SecureStore>(
  (ref) => const PlatformSecureStore(),
);
