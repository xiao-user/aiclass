import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../storage/secure_store.dart';

class GatewayEndpoint {
  const GatewayEndpoint({required this.baseUrl, this.token});

  final String baseUrl;

  final String? token;

  @override
  bool operator ==(Object other) =>
      other is GatewayEndpoint &&
      other.baseUrl == baseUrl &&
      other.token == token;

  @override
  int get hashCode => Object.hash(baseUrl, token);
}

class GatewayOverride {
  const GatewayOverride({this.baseUrl, this.token});

  final String? baseUrl;
  final String? token;
}

class GatewayEndpointStore {
  const GatewayEndpointStore(this._store, {this.production = false});

  final SecureStore _store;
  final bool production;

  Future<GatewayOverride> load() async {
    try {
      if (production) {
        final saved = await _store.read(SecureKeys.productionGatewayAccess);
        return switch (saved == null ? null : jsonDecode(saved)) {
          {'url': final String url, 'token': final String token} =>
            GatewayOverride(baseUrl: url, token: token),
          _ => const GatewayOverride(),
        };
      }
      return GatewayOverride(
        baseUrl: await _store.read(SecureKeys.gatewayUrl),
        token: await _store.read(SecureKeys.gatewayToken),
      );
    } on Object {
      return const GatewayOverride();
    }
  }

  Future<void> save(GatewayOverride value) async {
    if (production) {
      await _write(
        SecureKeys.productionGatewayAccess,
        value.baseUrl == null || value.token == null
            ? null
            : jsonEncode({'url': value.baseUrl, 'token': value.token}),
      );
      return;
    }
    await _write(SecureKeys.gatewayUrl, value.baseUrl);
    await _write(SecureKeys.gatewayToken, value.token);
  }

  Future<void> _write(String key, String? value) =>
      value == null ? _store.delete(key) : _store.write(key, value);
}

final gatewayEndpointStoreProvider = Provider<GatewayEndpointStore>(
  (ref) => GatewayEndpointStore(
    ref.watch(secureStoreProvider),
    production: ref.watch(appConfigProvider).isProduction,
  ),
);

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

  Future<void> update({String? baseUrl, String? token}) async {
    final config = ref.read(appConfigProvider);
    final store = ref.read(gatewayEndpointStoreProvider);
    final credential = _blankToNull(token);
    final value = GatewayOverride(
      baseUrl: config.isProduction
          ? (credential == null ? null : config.apiBaseUrl)
          : normalizeBaseUrl(baseUrl),
      token: credential,
    );
    await store.save(value);
    if (!ref.mounted) return;
    state = _resolve(config, value);
  }
}

GatewayEndpoint _resolve(AppConfig config, GatewayOverride saved) {
  if (config.isProduction) {
    return GatewayEndpoint(
      baseUrl: config.apiBaseUrl,
      token: saved.baseUrl == config.apiBaseUrl ? saved.token : null,
    );
  }
  return GatewayEndpoint(
    baseUrl: saved.baseUrl ?? config.apiBaseUrl,
    token: saved.token ?? _blankToNull(config.apiToken),
  );
}

String? _blankToNull(String? text) {
  final trimmed = text?.trim() ?? '';
  return trimmed.isEmpty ? null : trimmed;
}

String? normalizeBaseUrl(String? input) {
  var text = input?.trim() ?? '';
  if (text.isEmpty) return null;
  if (!text.contains('://')) text = 'http://$text';
  while (text.endsWith('/')) {
    text = text.substring(0, text.length - 1);
  }
  return text;
}

sealed class GatewayCheck {
  const GatewayCheck();
}

final class GatewayReachable extends GatewayCheck {
  const GatewayReachable({this.client, this.role});

  final String? client;
  final String? role;
}

final class GatewayUnauthorized extends GatewayCheck {
  const GatewayUnauthorized();
}

final class GatewayWrongRole extends GatewayCheck {
  const GatewayWrongRole();
}

final class GatewayUnreachable extends GatewayCheck {
  const GatewayUnreachable();
}

typedef GatewayChecker = Future<GatewayCheck> Function(
  String baseUrl,
  String? token,
);

final gatewayCheckerProvider = Provider<GatewayChecker>((ref) => checkGateway);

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
      followRedirects: false,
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
        final role = data is Map<String, dynamic>
            ? data['role'] as String?
            : null;
        if (role == 'board') return const GatewayWrongRole();
        return GatewayReachable(
          client: data is Map<String, dynamic>
              ? data['client'] as String?
              : null,
          role: role,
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
