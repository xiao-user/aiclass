import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../logging/app_logger.dart';
import '../storage/secure_store.dart';
import '../utils/ids.dart';
import 'sse.dart';

/// 访问 AI 网关的 Dio 实例。App 内不保存任何模型密钥，只携带用户自己的登录令牌。
final dioProvider = Provider<Dio>((ref) {
  final config = ref.watch(appConfigProvider);
  final log = AppLogger.get('http');
  final dio = Dio(
    BaseOptions(
      baseUrl: config.apiBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      sendTimeout: const Duration(seconds: 30),
      receiveTimeout: const Duration(seconds: 30),
      headers: {'Accept': 'application/json'},
    ),
  );
  dio.interceptors.addAll([
    RequestContextInterceptor(appVersion: config.appVersion),
    AuthInterceptor(ref.watch(secureStoreProvider)),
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

class AuthInterceptor extends Interceptor {
  AuthInterceptor(this._store);

  final SecureStore _store;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token = await _store.read(SecureKeys.accessToken);
    if (token != null) options.headers['Authorization'] = 'Bearer $token';
    handler.next(options);
  }
}
