import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/storage/app_database.dart';
import '../../core/storage/settings_store.dart';
import '../domain/app_preferences.dart';
import '../domain/parent_settings.dart';

final preferencesStoreProvider = Provider<SettingsStore<AppPreferences>>(
  (ref) => SettingsStore(
    database: ref.watch(appDatabaseProvider),
    key: 'preferences',
    fromJson: AppPreferences.fromJson,
    toJson: (value) => value.toJson(),
    defaults: const AppPreferences(),
  ),
);

final parentSettingsStoreProvider = Provider<SettingsStore<ParentSettings>>(
  (ref) => SettingsStore(
    database: ref.watch(appDatabaseProvider),
    key: 'parent',
    fromJson: ParentSettings.fromJson,
    toJson: (value) => value.toJson(),
    defaults: const ParentSettings(),
  ),
);

/// 启动时读出的初始值，由 bootstrap 注入，界面无需等待异步加载。
final initialPreferencesProvider = Provider<AppPreferences>(
  (ref) => const AppPreferences(),
);
final initialParentSettingsProvider = Provider<ParentSettings>(
  (ref) => const ParentSettings(),
);

final preferencesProvider =
    NotifierProvider<PreferencesController, AppPreferences>(
      PreferencesController.new,
    );

class PreferencesController extends Notifier<AppPreferences> {
  @override
  AppPreferences build() => ref.watch(initialPreferencesProvider);

  Future<void> update(AppPreferences Function(AppPreferences) change) async {
    state = change(state);
    await ref.read(preferencesStoreProvider).save(state);
  }
}

final parentSettingsProvider =
    NotifierProvider<ParentSettingsController, ParentSettings>(
      ParentSettingsController.new,
    );

class ParentSettingsController extends Notifier<ParentSettings> {
  @override
  ParentSettings build() => ref.watch(initialParentSettingsProvider);

  Future<void> update(ParentSettings Function(ParentSettings) change) async {
    state = change(state);
    await ref.read(parentSettingsStoreProvider).save(state);
  }
}
