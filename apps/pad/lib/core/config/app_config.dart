import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AppEnvironment { dev, staging, prod }

/// 编译期配置，通过 `--dart-define` 传入：
///
/// - `APP_ENV`：dev | staging | prod，默认 dev
/// - `API_BASE_URL`：AI 网关地址
/// - `API_TOKEN`：网关的访问令牌（网关 AUTH_MODE=token 时需要；不是模型密钥）。
///   开发者选项里也能改网关地址和令牌，不用重新打包
/// - `USE_MOCK`：是否使用模拟服务，默认 dev 为 true，其余为 false
/// - `SEED_DEMO`：首次启动是否填充示例数据，默认 dev 为 true
/// - `APP_VERSION`：随请求上报的版本号
/// - `NATIVE_INK`：是否使用原生低延迟手写，默认 true；设为 false 可以对比、排查问题
///   （docs/tech/native-ink.md）
class AppConfig {
  const AppConfig({
    required this.environment,
    required this.apiBaseUrl,
    required this.useMockServices,
    required this.seedDemoData,
    required this.appVersion,
    required this.nativeInk,
    this.apiToken,
  });

  factory AppConfig.fromEnvironment() {
    const envName = String.fromEnvironment('APP_ENV', defaultValue: 'dev');
    final environment = AppEnvironment.values.firstWhere(
      (e) => e.name == envName,
      orElse: () => AppEnvironment.dev,
    );
    final isDev = environment == AppEnvironment.dev;
    return AppConfig(
      environment: environment,
      apiBaseUrl: const String.fromEnvironment(
        'API_BASE_URL',
        defaultValue: 'https://api.aiclass.example.com',
      ),
      useMockServices: const bool.hasEnvironment('USE_MOCK')
          ? const bool.fromEnvironment('USE_MOCK')
          : isDev,
      seedDemoData: const bool.hasEnvironment('SEED_DEMO')
          ? const bool.fromEnvironment('SEED_DEMO')
          : isDev,
      appVersion: const String.fromEnvironment(
        'APP_VERSION',
        defaultValue: '0.1.0',
      ),
      nativeInk: const bool.fromEnvironment('NATIVE_INK', defaultValue: true),
      apiToken: const String.fromEnvironment('API_TOKEN'),
    );
  }

  final AppEnvironment environment;
  final String apiBaseUrl;
  final bool useMockServices;
  final bool seedDemoData;
  final String appVersion;
  final bool nativeInk;

  /// 网关的访问令牌（编译期配置，可以为空）。
  final String? apiToken;

  bool get isProduction => environment == AppEnvironment.prod;

  /// 开发者选项（切换模拟服务、重置数据等）只在非正式环境出现。
  bool get showDeveloperOptions => !isProduction;
}

final appConfigProvider = Provider<AppConfig>(
  (ref) => AppConfig.fromEnvironment(),
);

enum ServiceMode { mock, remote }

/// 当前使用模拟服务还是远程 AI 网关。各仓库实现据此切换，开发环境可在设置页修改。
final serviceModeProvider =
    NotifierProvider<ServiceModeController, ServiceMode>(
      ServiceModeController.new,
    );

class ServiceModeController extends Notifier<ServiceMode> {
  @override
  ServiceMode build() => ref.watch(appConfigProvider).useMockServices
      ? ServiceMode.mock
      : ServiceMode.remote;

  void select(ServiceMode mode) => state = mode;
}
