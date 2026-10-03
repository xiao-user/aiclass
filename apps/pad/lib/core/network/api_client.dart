import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../logging/app_logger.dart';
import '../storage/secure_store.dart';
import '../utils/ids.dart';
import 'gateway_endpoint.dart';
import 'sse.dart';

/// 访问 AI 网关的 Dio 实例。App 内不保存任何模型密钥，只携带网关的访问令牌（或用户自己的登录令牌）。
///
/// 网关地址和令牌改了（开发者选项里），这个实例连同依赖它的仓库一起重建。
final dioProvider = Provider<Dio>((ref) {
  final config = ref.watch(appConfigProvider);
  final endpoint = ref.watch(gatewayEndpointProvider);
  final log = AppLogger.get('http');
  final dio = Dio(
    BaseOptions(
      baseUrl: endpoint.baseUrl,
      connectTimeout: const Duration(seconds: 10),
      sendTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
      headers: {'Accept': 'application/json'},
    ),
  );
  dio.interceptors.addAll([
    RequestContextInterceptor(appVersion: config.appVersion),
    AuthInterceptor(
      ref.watch(secureStoreProvider),
      gatewayToken: endpoint.token,
    ),
    if (!config.isProduction)
      LogInterceptor(
        requestHeader: false,
        responseHeader: false,
        logPrint: (line) => log.fine(line.toString()),
      ),
  ]);
  ref.onDispose(dio.close);
  return dio;
});

final sseClientProvider = Provider<SseClient>(
  (ref) => SseClient(ref.watch(dioProvider)),
);

/// 给每个请求加上追踪信息，网关据此串联日志。
class RequestContextInterceptor extends Interceptor {
  RequestContextInterceptor({required this.appVersion});

  final String appVersion;

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    options.headers['X-Request-Id'] = newId();
    options.headers['X-App-Version'] = appVersion;
    options.headers['X-Platform'] = defaultTargetPlatform.name;
    handler.next(options);
  }
}

/// 加上 Authorization：有网关令牌（编译期配置或开发者选项）就用它，否则用登录令牌。
class AuthInterceptor extends Interceptor {
  AuthInterceptor(this._store, {this.gatewayToken});

  final SecureStore _store;
  final String? gatewayToken;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = gatewayToken ?? await _store.read(SecureKeys.accessToken);
    if (token != null) options.headers['Authorization'] = 'Bearer $token';
    handler.next(options);
  }
}
