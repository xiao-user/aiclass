import 'dart:async';
import 'dart:ui';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/app.dart';
import 'app/demo_seeder.dart';
import 'core/config/app_config.dart';
import 'core/logging/app_logger.dart';
import 'core/network/gateway_endpoint.dart';
import 'core/platform/speech_engine.dart';
import 'core/storage/app_database.dart';
import 'shared/data/profile_repository.dart';
import 'shared/data/settings_providers.dart';
import 'shared/feedback/audioplayers_sound_player.dart';
import 'shared/feedback/feedback_providers.dart';

/// 启动流程：配置 → 日志与全局错误处理 → 本地数据库 → 读取启动期需要的状态 → runApp。
///
/// 档案和设置在这里同步读好并注入 ProviderScope，路由守卫和首屏因此不需要等待异步加载。
Future<void> bootstrap() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = AppConfig.fromEnvironment();
  AppLogger.setup(verbose: !config.isProduction);
  final log = AppLogger.get('bootstrap');

  FlutterError.onError = (details) {
    FlutterError.presentError(details);
    log.severe('Flutter error', details.exception, details.stack);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    log.severe('Uncaught error', error, stack);
    return true;
  };

  final database = await AppDatabase.open();
  if (config.seedDemoData) {
    try {
      await DemoSeeder(database).seed();
    } on Object catch (error, stack) {
      log.warning('demo seeding failed', error, stack);
    }
  }

  final container = ProviderContainer(
    overrides: [
      appConfigProvider.overrideWithValue(config),
      appDatabaseProvider.overrideWithValue(database),
    ],
  );
  final profile = await container.read(profileRepositoryProvider).loadCurrent();
  final preferences = await container.read(preferencesStoreProvider).load();
  final parentSettings = await container
      .read(parentSettingsStoreProvider)
      .load();
  final gatewayOverride = await container
      .read(gatewayEndpointStoreProvider)
      .load();
  container.dispose();

  log.info(
    'start env=${config.environment.name} mock=${config.useMockServices}',
  );

  runApp(
    ProviderScope(
      overrides: [
        appConfigProvider.overrideWithValue(config),
        appDatabaseProvider.overrideWithValue(database),
        initialProfileProvider.overrideWithValue(profile),
        initialPreferencesProvider.overrideWithValue(preferences),
        initialParentSettingsProvider.overrideWithValue(parentSettings),
        initialGatewayOverrideProvider.overrideWithValue(gatewayOverride),
        // 真正的音效播放器（测试里是静音的）
        soundPlayerProvider.overrideWith((ref) {
          final player = AudioplayersSoundPlayer();
          ref.onDispose(player.dispose);
          return player;
        }),
        // 板书讲解的语音：系统的语音合成（测试里不出声）
        speechEngineProvider.overrideWith((ref) => ChannelSpeechEngine()),
      ],
      // 失败交给界面上的「重试」，不让 Riverpod 在后台静默重试
      retry: (retryCount, error) => null,
      child: const AiClassApp(),
    ),
  );
}
