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
        soundPlayerProvider.overrideWith((ref) {
          final player = AudioplayersSoundPlayer();
          ref.onDispose(player.dispose);
          return player;
        }),
        speechEngineProvider.overrideWith((ref) => ChannelSpeechEngine()),
      ],
      retry: (retryCount, error) => null,
      child: const AiClassApp(),
    ),
  );
}
