import 'package:shared_preferences/shared_preferences.dart';

/// A tiny key–value store for settings (theme, currency, budget…).
///
/// An interface again: the app uses [SharedPreferencesStore] (data saved
/// on the phone), tests use an in-memory map. `SettingsProvider` only
/// knows this interface.
abstract interface class SettingsStore {
  /// The text saved under [key], or null.
  String? getString(String key);

  /// The whole number saved under [key], or null.
  int? getInt(String key);

  /// The true/false value saved under [key], or null.
  bool? getBool(String key);

  /// Saves text.
  Future<void> setString(String key, String value);

  /// Saves a whole number.
  Future<void> setInt(String key, int value);

  /// Saves true/false.
  Future<void> setBool(String key, bool value);

  /// Deletes the value under [key].
  Future<void> remove(String key);
}

/// [SettingsStore] backed by the `shared_preferences` plugin.
///
/// On Android the values end up in an XML file in the app's private
/// folder. We use `SharedPreferencesWithCache`, the API the plugin
/// recommends for new apps: it reads everything once at start-up, so the
/// `get…` calls below are instant (no `await`).
class SharedPreferencesStore implements SettingsStore {
  SharedPreferencesStore._(this._prefs);

  final SharedPreferencesWithCache _prefs;

  /// Opens the store. Only keys in [allowList] can be read or written.
  static Future<SharedPreferencesStore> create(Set<String> allowList) async {
    final SharedPreferencesWithCache prefs =
        await SharedPreferencesWithCache.create(
          cacheOptions: SharedPreferencesWithCacheOptions(allowList: allowList),
        );
    return SharedPreferencesStore._(prefs);
  }

  @override
  String? getString(String key) => _prefs.getString(key);

  @override
  int? getInt(String key) => _prefs.getInt(key);

  @override
  bool? getBool(String key) => _prefs.getBool(key);

  @override
  Future<void> setString(String key, String value) =>
      _prefs.setString(key, value);

  @override
  Future<void> setInt(String key, int value) => _prefs.setInt(key, value);

  @override
  Future<void> setBool(String key, bool value) => _prefs.setBool(key, value);

  @override
  Future<void> remove(String key) => _prefs.remove(key);
}
