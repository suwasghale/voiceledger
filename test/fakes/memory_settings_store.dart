import 'package:voiceledger/data/settings_store.dart';

/// A [SettingsStore] that keeps values in a Map (tests only).
class MemorySettingsStore implements SettingsStore {
  /// Creates a store, optionally with some values already saved.
  MemorySettingsStore([Map<String, Object>? initial])
    : values = <String, Object>{...?initial};

  /// Everything "saved" so far (tests can inspect it).
  final Map<String, Object> values;

  @override
  String? getString(String key) => values[key] as String?;

  @override
  int? getInt(String key) => values[key] as int?;

  @override
  bool? getBool(String key) => values[key] as bool?;

  @override
  Future<void> setString(String key, String value) async => values[key] = value;

  @override
  Future<void> setInt(String key, int value) async => values[key] = value;

  @override
  Future<void> setBool(String key, bool value) async => values[key] = value;

  @override
  Future<void> remove(String key) async => values.remove(key);
}
