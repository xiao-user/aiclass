import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../storage/secure_store.dart';

/// App 当前连接的 AI 网关：地址和访问令牌。
///
/// 默认来自编译期配置（`API_BASE_URL`、`API_TOKEN`）；开发者选项里改过的话，用改过的。
/// 这样 Mac 换了 IP、或者要换成云上的网关，都不用重新打包（iPad 免费签名的包 7 天就要重装）。
class GatewayEndpoint {
  const GatewayEndpoint({required this.baseUrl, this.token});

  final String baseUrl;

  /// 网关的访问令牌（不是模型密钥）；没有时请求不带 Authorization。
  final String? token;

  @override
  bool operator ==(Object other) =>
      other is GatewayEndpoint &&
      other.baseUrl == baseUrl &&
      other.token == token;

  @override
  int get hashCode => Object.hash(baseUrl, token);
}

/// 开发者在设置页里改过的地址和令牌；null 表示没改过，用编译期配置。
class GatewayOverride {
  const GatewayOverride({this.baseUrl, this.token});

  final String? baseUrl;
  final String? token;
}

/// 改过的地址和令牌存在安全存储里（令牌是敏感数据）。
class GatewayEndpointStore {
  const GatewayEndpointStore(this._store);

  final SecureStore _store;

  Future<GatewayOverride> load() async {
    try {
      return GatewayOverride(
        baseUrl: await _store.read(SecureKeys.gatewayUrl),
        token: await _store.read(SecureKeys.gatewayToken),
      );
    } on Object {
      // 安全存储不可用（个别模拟器）：当作没改过，用编译期配置
      return const GatewayOverride();
    }
  }

  Future<void> save(GatewayOverride value) async {
    await _write(SecureKeys.gatewayUrl, value.baseUrl);
    await _write(SecureKeys.gatewayToken, value.token);
  }

  Future<void> _write(String key, String? value) =>
      value == null ? _store.delete(key) : _store.write(key, value);
}

final gatewayEndpointStoreProvider = Provider<GatewayEndpointStore>(
  (ref) => GatewayEndpointStore(ref.watch(secureStoreProvider)),
);

/// 启动时读出的覆盖值，由 bootstrap 注入，网络层因此不需要等待异步加载。
final initialGatewayOverrideProvider = Provider<GatewayOverride>(
  (ref) => const GatewayOverride(),
);

final gatewayEndpointProvider =
    NotifierProvider<GatewayEndpointController, GatewayEndpoint>(
      GatewayEndpointController.new,
    );

class GatewayEndpointController extends Notifier<GatewayEndpoint> {
  @override
  GatewayEndpoint build() => _resolve(
    ref.watch(appConfigProvider),
    ref.watch(initialGatewayOverrideProvider),
  );

  /// 保存新的地址和令牌；留空表示用编译期配置。
  Future<void> update({String? baseUrl, String? token}) async {
    final config = ref.read(appConfigProvider);
    final store = ref.read(gatewayEndpointStoreProvider);
    final value = GatewayOverride(
      baseUrl: normalizeBaseUrl(baseUrl),
      token: _blankToNull(token),
    );
    await store.save(value);
    if (!ref.mounted) return;
    state = _resolve(config, value);
  }
}

GatewayEndpoint _resolve(AppConfig config, GatewayOverride saved) =>
    GatewayEndpoint(
      baseUrl: saved.baseUrl ?? config.apiBaseUrl,
      token: saved.token ?? _blankToNull(config.apiToken),
    );

String? _blankToNull(String? text) {
  final trimmed = text?.trim() ?? '';
  return trimmed.isEmpty ? null : trimmed;
}

/// 整理手输的网关地址：去掉空白和末尾的斜杠；没写协议时补 `http://`（局域网地址常常直接写 IP）。
/// 什么也没写返回 null。
String? normalizeBaseUrl(String? input) {
  var text = input?.trim() ?? '';
  if (text.isEmpty) return null;
  if (!text.contains('://')) text = 'http://$text';
  while (text.endsWith('/')) {
    text = text.substring(0, text.length - 1);
  }
  return text;
}

// ---------------------------------------------------------------- 测试连接

/// 「测试连接」的结果。
sealed class GatewayCheck {
  const GatewayCheck();
}

/// 连上了。[client] 是网关给这个令牌起的标签（例如 ipad-liu）；旧版网关没有这个接口时为 null。
final class GatewayReachable extends GatewayCheck {
  const GatewayReachable({this.client});

  final String? client;
}

/// 连上了，但令牌不对或者没有填。
final class GatewayUnauthorized extends GatewayCheck {
  const GatewayUnauthorized();
}

/// 连不上：地址不对、网络不通、网关没开。
final class GatewayUnreachable extends GatewayCheck {
  const GatewayUnreachable();
}

typedef GatewayChecker = Future<GatewayCheck> Function(
  String baseUrl,
  String? token,
);

/// 「测试连接」用的检查函数；测试里换成假的。
final gatewayCheckerProvider = Provider<GatewayChecker>((ref) => checkGateway);

/// 试一试这个地址和令牌能不能用：`GET /v1/whoami`（只验证令牌，不调用模型）。
///
/// 旧版网关没有这个接口（404）时，退一步看 `/healthz` 通不通。[adapter] 给测试替换网络层。
Future<GatewayCheck> checkGateway(
  String baseUrl,
  String? token, {
  HttpClientAdapter? adapter,
}) async {
  final dio = Dio(
    BaseOptions(
      baseUrl: baseUrl,
      connectTimeout: const Duration(seconds: 6),
      receiveTimeout: const Duration(seconds: 8),
      validateStatus: (_) => true,
    ),
  );
  if (adapter != null) dio.httpClientAdapter = adapter;
  try {
    final response = await dio.get<Object?>(
      '/v1/whoami',
      options: Options(
        headers: {if (token != null) 'Authorization': 'Bearer $token'},
      ),
    );
    switch (response.statusCode) {
      case 200:
        final data = response.data;
        return GatewayReachable(
          client: data is Map<String, dynamic>
              ? data['client'] as String?
              : null,
        );
      case 401:
        return const GatewayUnauthorized();
      case 404:
        final health = await dio.get<Object?>('/healthz');
        return health.statusCode == 200
            ? const GatewayReachable()
            : const GatewayUnreachable();
      default:
        return const GatewayUnreachable();
    }
  } on DioException {
    return const GatewayUnreachable();
  } finally {
    dio.close();
  }
}
