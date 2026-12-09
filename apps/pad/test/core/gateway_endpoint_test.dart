import 'dart:convert';
import 'dart:typed_data';

import 'package:aiclass_pad/core/config/app_config.dart';
import 'package:aiclass_pad/core/network/api_client.dart';
import 'package:aiclass_pad/core/network/gateway_endpoint.dart';
import 'package:aiclass_pad/core/storage/secure_store.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeNetwork implements HttpClientAdapter {
  _FakeNetwork(this.routes);

  final Map<String, ResponseBody Function()> routes;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    final route = routes[options.path];
    if (route == null) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'unreachable',
      );
    }
    return route();
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _json(Object body, [int status = 200]) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: [Headers.jsonContentType],
  },
);

AppConfig _config({
  String? token,
  String buildNumber = '',
  String gitCommit = '',
}) => AppConfig(
  environment: AppEnvironment.dev,
  apiBaseUrl: 'http://192.168.2.105:8787',
  useMockServices: false,
  seedDemoData: false,
  appVersion: 'test',
  nativeInk: false,
  apiToken: token,
  buildNumber: buildNumber,
  gitCommit: gitCommit,
);

ProviderContainer _container({
  String? token,
  GatewayOverride saved = const GatewayOverride(),
  SecureStore? store,
  AppConfig? config,
}) {
  final container = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(config ?? _config(token: token)),
      initialGatewayOverrideProvider.overrideWithValue(saved),
      secureStoreProvider.overrideWithValue(store ?? InMemorySecureStore()),
    ],
  );
  addTearDown(container.dispose);
  return container;
}

void main() {
  group('网关地址和令牌', () {
    test('没改过时用编译期配置', () {
      final container = _container(token: 'from-build');
      final endpoint = container.read(gatewayEndpointProvider);
      expect(endpoint.baseUrl, 'http://192.168.2.105:8787');
      expect(endpoint.token, 'from-build');
      expect(_container().read(gatewayEndpointProvider).token, isNull);
    });

    test('开发者改过的优先，重启后（initial 注入）仍然生效', () {
      final container = _container(
        token: 'from-build',
        saved: const GatewayOverride(
          baseUrl: 'https://api.example.com',
          token: 'from-settings',
        ),
      );
      final endpoint = container.read(gatewayEndpointProvider);
      expect(endpoint.baseUrl, 'https://api.example.com');
      expect(endpoint.token, 'from-settings');
    });

    test('公开版本固定使用 HTTPS，并将凭据单独绑定到学习服务', () async {
      const config = AppConfig(
        environment: AppEnvironment.prod,
        apiBaseUrl: cloudGatewayOrigin,
        useMockServices: false,
        seedDemoData: false,
        appVersion: 'test',
        nativeInk: false,
        apiToken: 'build-token',
      );
      final store = InMemorySecureStore();
      await GatewayEndpointStore(store).save(
        const GatewayOverride(baseUrl: 'http://localhost:8787', token: 'local'),
      );
      final initial = await GatewayEndpointStore(
        store,
        production: true,
      ).load();
      final container = _container(
        config: config,
        store: store,
        saved: initial,
      );
      final controller = container.read(gatewayEndpointProvider.notifier);
      final endpoint = container.read(gatewayEndpointProvider);
      expect(endpoint.baseUrl, cloudGatewayOrigin);
      expect(endpoint.token, isNull);
      await controller.update(baseUrl: 'http://localhost:8787', token: 'pad');
      final restored = await GatewayEndpointStore(
        store,
        production: true,
      ).load();
      expect(restored.baseUrl, cloudGatewayOrigin);
      expect(restored.token, 'pad');
      expect(await store.read(SecureKeys.gatewayToken), 'local');
      expect(container.read(dioProvider).options.followRedirects, isFalse);
    });
    test('保存会整理地址、写入安全存储，并让 Dio 换到新地址', () async {
      final store = InMemorySecureStore();
      final container = _container(store: store);
      expect(
        container.read(dioProvider).options.baseUrl,
        'http://192.168.2.105:8787',
      );

      await container
          .read(gatewayEndpointProvider.notifier)
          .update(baseUrl: '  10.0.0.8:8787/  ', token: ' tok-1 ');

      final endpoint = container.read(gatewayEndpointProvider);
      expect(endpoint.baseUrl, 'http://10.0.0.8:8787');
      expect(endpoint.token, 'tok-1');
      expect(await store.read(SecureKeys.gatewayUrl), 'http://10.0.0.8:8787');
      expect(await store.read(SecureKeys.gatewayToken), 'tok-1');
      expect(
        container.read(dioProvider).options.baseUrl,
        'http://10.0.0.8:8787',
      );

      final saved = await GatewayEndpointStore(store).load();
      expect(saved.baseUrl, 'http://10.0.0.8:8787');
      expect(saved.token, 'tok-1');
    });

    test('留空表示恢复编译期配置，并清掉存储', () async {
      final store = InMemorySecureStore();
      final container = _container(token: 'from-build', store: store);
      final controller = container.read(gatewayEndpointProvider.notifier);
      await controller.update(baseUrl: 'http://x:1', token: 'tok');
      await controller.update(baseUrl: '   ', token: '');

      final endpoint = container.read(gatewayEndpointProvider);
      expect(endpoint.baseUrl, 'http://192.168.2.105:8787');
      expect(endpoint.token, 'from-build');
      expect(await store.read(SecureKeys.gatewayUrl), isNull);
      expect(await store.read(SecureKeys.gatewayToken), isNull);
    });

    test('安全存储读不出来时当作没改过', () async {
      final saved = await GatewayEndpointStore(_BrokenStore()).load();
      expect(saved.baseUrl, isNull);
      expect(saved.token, isNull);
    });

    test('整理手输的地址', () {
      expect(normalizeBaseUrl(null), isNull);
      expect(normalizeBaseUrl('   '), isNull);
      expect(normalizeBaseUrl('192.168.1.5:8787'), 'http://192.168.1.5:8787');
      expect(
        normalizeBaseUrl('https://api.example.com//'),
        'https://api.example.com',
      );
      expect(
        normalizeBaseUrl('http://localhost:8787'),
        'http://localhost:8787',
      );
    });
  });

  group('请求头里的令牌', () {
    Future<String?> authorizationSentBy(AuthInterceptor interceptor) async {
      final network = _FakeNetwork({'/ping': () => _json({})});
      final dio = Dio(BaseOptions(baseUrl: 'http://gateway'))
        ..httpClientAdapter = network
        ..interceptors.add(interceptor);
      await dio.get<void>('/ping');
      return network.requests.single.headers['Authorization'] as String?;
    }

    test('网关令牌优先，其次是登录令牌，都没有就不带', () async {
      final store = InMemorySecureStore();
      expect(await authorizationSentBy(AuthInterceptor(store)), isNull);

      await store.write(SecureKeys.accessToken, 'login-token');
      expect(
        await authorizationSentBy(AuthInterceptor(store)),
        'Bearer login-token',
      );
      expect(
        await authorizationSentBy(
          AuthInterceptor(store, gatewayToken: 'gateway-token'),
        ),
        'Bearer gateway-token',
      );
    });
  });

  group('请求头里的版本', () {
    test('带构建号和提交号，网关日志能看出是哪个包发的请求', () async {
      final container = _container(
        config: _config(buildNumber: '412', gitCommit: 'ab12cd34-dirty'),
      );
      final network = _FakeNetwork({'/ping': () => _json({})});
      container.read(dioProvider).httpClientAdapter = network;

      await container.read(dioProvider).get<void>('/ping');

      expect(
        network.requests.single.headers['X-App-Version'],
        'test+412.ab12cd34-dirty',
      );
    });

    test('没传构建信息时只有版本号', () {
      expect(_config().fullVersion, 'test');
      expect(_config(gitCommit: 'ab12cd34').fullVersion, 'test+ab12cd34');
    });
  });

  group('测试连接', () {
    test('连上了，并拿到令牌的标签', () async {
      final network = _FakeNetwork({
        '/v1/whoami': () => _json({'client': 'ipad-liu', 'role': 'student'}),
      });
      final result = await checkGateway('http://gw', 'tok', adapter: network);
      expect((result as GatewayReachable).client, 'ipad-liu');
      expect(result.role, 'student');
      expect(network.requests.single.headers['Authorization'], 'Bearer tok');
    });

    test('大屏令牌不能当作学生令牌使用', () async {
      final network = _FakeNetwork({
        '/v1/whoami': () => _json({'client': 'board', 'role': 'board'}),
      });
      expect(
        await checkGateway('http://gw', 'board-token', adapter: network),
        isA<GatewayWrongRole>(),
      );
    });

    test('开发模式的网关不要令牌，也能连上', () async {
      final network = _FakeNetwork({
        '/v1/whoami': () => _json({'client': 'dev'}),
      });
      final result = await checkGateway('http://gw', null, adapter: network);
      expect(result, isA<GatewayReachable>());
      expect(
        network.requests.single.headers.containsKey('Authorization'),
        isFalse,
      );
    });

    test('令牌不对', () async {
      final network = _FakeNetwork({
        '/v1/whoami': () => _json({
          'error': {'code': 'unauthorized'},
        }, 401),
      });
      expect(
        await checkGateway('http://gw', 'bad', adapter: network),
        isA<GatewayUnauthorized>(),
      );
    });

    test('旧版网关没有 whoami：healthz 通就算连上了（不知道令牌对不对）', () async {
      final network = _FakeNetwork({
        '/v1/whoami': () => _json({}, 404),
        '/healthz': () => _json({'status': 'ok'}),
      });
      final result = await checkGateway('http://gw', null, adapter: network);
      expect((result as GatewayReachable).client, isNull);

      final notOurs = _FakeNetwork({
        '/v1/whoami': () => _json({}, 404),
        '/healthz': () => _json({}, 404),
      });
      expect(
        await checkGateway('http://other', null, adapter: notOurs),
        isA<GatewayUnreachable>(),
      );
    });

    test('地址连不上、服务出错都算连不上', () async {
      expect(
        await checkGateway('http://nowhere', null, adapter: _FakeNetwork({})),
        isA<GatewayUnreachable>(),
      );
      final broken = _FakeNetwork({'/v1/whoami': () => _json({}, 500)});
      expect(
        await checkGateway('http://gw', null, adapter: broken),
        isA<GatewayUnreachable>(),
      );
    });
  });
}

class _BrokenStore implements SecureStore {
  @override
  Future<String?> read(String key) async => throw StateError('keychain locked');

  @override
  Future<void> write(String key, String value) async {}

  @override
  Future<void> delete(String key) async {}
}
