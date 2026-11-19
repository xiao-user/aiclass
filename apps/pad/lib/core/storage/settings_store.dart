import 'package:sembast/sembast.dart';

import 'app_database.dart';

class SettingsStore<T> {
  SettingsStore({
    required this._database,
    required this.key,
    required this.fromJson,
    required this.toJson,
    required this.defaults,
  });

  final AppDatabase _database;
  final String key;
  final T Function(Map<String, dynamic> json) fromJson;
  final Map<String, dynamic> Function(T value) toJson;
  final T defaults;

  RecordRef<String, Map<String, Object?>> get _record =>
      AppDatabase.settings.record(key);

  Future<T> load() async {
    final json = await _record.get(_database.db);
    return json == null ? defaults : fromJson(json);
  }

  Future<void> save(T value) => _record.put(_database.db, toJson(value));
}
