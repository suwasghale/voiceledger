import '../data/settings_store.dart';

/// Login details and sync bookkeeping, saved with SharedPreferences
/// (same [SettingsStore] as the other settings).
///
/// The token is kept on the phone only. It is *not* a password: logging
/// out deletes it here, and the server can revoke it.
class SyncSession {
  /// Wraps the settings store.
  SyncSession(this._store);

  final SettingsStore _store;

  static const String _kUrl = 'api_base_url';
  static const String _kToken = 'api_token';
  static const String _kUser = 'api_username';
  static const String _kLastSync = 'api_last_sync';
  static const String _kLastError = 'api_last_error';

  /// Every key used here (needed by SharedPreferencesWithCache).
  static const Set<String> keys = <String>{
    _kUrl,
    _kToken,
    _kUser,
    _kLastSync,
    _kLastError,
  };

  /// Where the Android emulator finds a server running on the laptop.
  static const String defaultBaseUrl = 'http://10.0.2.2:8000';

  /// Server address.
  String get baseUrl => _store.getString(_kUrl) ?? defaultBaseUrl;

  /// Login token, or null when logged out.
  String? get token => _store.getString(_kToken);

  /// Logged-in username, or null.
  String? get username => _store.getString(_kUser);

  /// True after a successful login/register.
  bool get isLoggedIn => token != null;

  /// The server's time at the start of the last successful sync.
  DateTime? get lastSync =>
      DateTime.tryParse(_store.getString(_kLastSync) ?? '');

  /// The error of the last failed sync (cleared after a good one).
  String? get lastError => _store.getString(_kLastError);

  /// Saves the server address.
  Future<void> setBaseUrl(String url) => _store.setString(_kUrl, url);

  /// Saves a successful login.
  Future<void> logIn({required String token, required String username}) async {
    await _store.setString(_kToken, token);
    await _store.setString(_kUser, username);
    // A different account must start with a full download.
    await _store.remove(_kLastSync);
    await _store.remove(_kLastError);
  }

  /// Forgets the token (local data stays on the phone).
  Future<void> logOut() async {
    await _store.remove(_kToken);
    await _store.remove(_kUser);
    await _store.remove(_kLastSync);
    await _store.remove(_kLastError);
  }

  /// Records the result of a sync.
  Future<void> recordSync({DateTime? serverTime, String? error}) async {
    if (error != null) {
      await _store.setString(_kLastError, error);
      return;
    }
    await _store.remove(_kLastError);
    if (serverTime != null) {
      await _store.setString(_kLastSync, serverTime.toUtc().toIso8601String());
    }
  }
}
