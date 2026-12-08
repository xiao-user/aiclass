import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../logging/app_logger.dart';
import '../storage/secure_store.dart';
import '../utils/ids.dart';
import 'gateway_endpoint.dart';
import 'sse.dart';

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
      followRedirects: !config.isProduction,
      headers: {'Accept': 'application/json'},
    ),
  );
  dio.interceptors.addAll([
    RequestContextInterceptor(appVersion: config.fullVersion),
    AuthInterceptor(
      ref.watch(secureStoreProvider),
      gatewayToken: endpoint.token,
      useDeviceToken: !config.isProduction,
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
  AuthInterceptor(this._store, {this.gatewayToken, this.useDeviceToken = true});

  final SecureStore _store;
  final String? gatewayToken;
  final bool useDeviceToken;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final token =
        gatewayToken ??
        (useDeviceToken ? await _store.read(SecureKeys.accessToken) : null);
    if (token != null) options.headers['Authorization'] = 'Bearer $token';
    handler.next(options);
  }
}
