import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

enum AppEnvironment { dev, staging, prod }

const cloudGatewayOrigin = 'https://134.175.143.14';

class AppConfig {
  const AppConfig({
    required this.environment,
    required this.apiBaseUrl,
    required this.useMockServices,
    required this.seedDemoData,
    required this.appVersion,
    required this.nativeInk,
    this.apiToken,
    this.buildNumber,
    this.gitCommit,
  });

  factory AppConfig.fromEnvironment() {
    const envName = String.fromEnvironment(
      'APP_ENV',
      defaultValue: kReleaseMode ? 'prod' : 'dev',
    );
    final environment = AppEnvironment.values.firstWhere(
      (e) => e.name == envName,
      orElse: () => AppEnvironment.dev,
    );
    final isDev = environment == AppEnvironment.dev;
    const configuredGateway = String.fromEnvironment('API_BASE_URL');
    final origin = Uri.tryParse(configuredGateway);
    final validOverride =
        configuredGateway.isNotEmpty &&
        (environment != AppEnvironment.prod ||
            (origin != null &&
                origin.scheme == 'https' &&
                origin.host.isNotEmpty &&
                origin.userInfo.isEmpty));
    return AppConfig(
      environment: environment,
      apiBaseUrl: validOverride
          ? configuredGateway
          : (isDev ? 'http://localhost:8787' : cloudGatewayOrigin),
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
      apiToken: environment == AppEnvironment.prod
          ? null
          : const String.fromEnvironment('API_TOKEN'),
      buildNumber: const String.fromEnvironment('BUILD_NUMBER'),
      gitCommit: const String.fromEnvironment('GIT_SHA'),
    );
  }

  final AppEnvironment environment;
  final String apiBaseUrl;
  final bool useMockServices;
  final bool seedDemoData;
  final String appVersion;
  final bool nativeInk;

  final String? apiToken;
  final String? buildNumber;
  final String? gitCommit;

  String get fullVersion {
    final build = [
      buildNumber,
      gitCommit,
    ].nonNulls.where((part) => part.isNotEmpty);
    return build.isEmpty ? appVersion : '$appVersion+${build.join('.')}';
  }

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
