import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AppEnvironment { dev, staging, prod }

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

  final String? apiToken;

  bool get isProduction => environment == AppEnvironment.prod;

  bool get showDeveloperOptions => !isProduction;
}

final appConfigProvider = Provider<AppConfig>(
  (ref) => AppConfig.fromEnvironment(),
);

enum ServiceMode { mock, remote }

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
