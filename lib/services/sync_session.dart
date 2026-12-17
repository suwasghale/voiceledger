import 'package:flutter/foundation.dart';

import '../data/settings_store.dart';
import 'api_client.dart';

/// Login details and sync bookkeeping, saved with SharedPreferences
/// (same [SettingsStore] as the other settings).
///
/// The token is kept on the phone only. It is *not* a password: logging
/// out deletes it here, and the server can revoke it.
class SyncSession {
  /// Wraps the settings store.
  SyncSession(this._store);

  final SettingsStore _store;

  static const _owner = 'ledger_owner';
  static const _configured = String.fromEnvironment('VOICELEDGER_API');

  /// Release builds use only a fixed HTTPS origin.
  static bool get enabled {
    final uri = Uri.tryParse(_configured);
    return kDebugMode ||
        (uri != null &&
            uri.scheme == 'https' &&
            uri.host.isNotEmpty &&
            uri.userInfo.isEmpty &&
            !uri.hasQuery &&
            !uri.hasFragment &&
            (uri.path.isEmpty || uri.path == '/'));
  }

  /// Only development builds allow editing the endpoint.
  static bool get editable => kDebugMode && _configured.isEmpty;

  static const String _kUrl = 'api_base_url';
  static const String _kToken = 'api_token';
  static const String _kUser = 'api_username';
  static const String _kLastSync = 'api_last_sync';
  static const String _kLastError = 'api_last_error';

  /// Every key used here (needed by SharedPreferencesWithCache).
  static const Set<String> keys = <String>{
    _owner,
    _kUrl,
    _kToken,
    _kUser,
    _kLastSync,
    _kLastError,
  };

  /// Where the Android emulator finds a server running on the laptop.
  static const String defaultBaseUrl = 'http://10.0.2.2:8000';

  /// Server address.
  String get baseUrl => editable
      ? _store.getString(_kUrl) ?? defaultBaseUrl
      : ApiClient.normaliseBaseUrl(_configured);

  /// Login token, or null when logged out.
  String? get token => _store.getString(_kToken);

  /// Logged-in username, or null.
  String? get username => _store.getString(_kUser);

  /// True after a successful login/register.
  bool get isLoggedIn =>
      enabled &&
      token != null &&
      username != null &&
      (_store.getString(_kUrl) ?? defaultBaseUrl) == baseUrl;

  /// The server's time at the start of the last successful sync.
  DateTime? get lastSync =>
      DateTime.tryParse(_store.getString(_kLastSync) ?? '');

  /// The error of the last failed sync (cleared after a good one).
  String? get lastError => _store.getString(_kLastError);

  /// Existing ledger owners can only sign back into their original account.
  bool get hasOwner => _store.getString(_owner) != null || username != null;

  /// Saves the server address.
  Future<void> setBaseUrl(String url) async {
    if (!editable || isLoggedIn) return;
    if (_store.getString(_owner) != null && url != baseUrl) {
      throw const NetworkException('Use the original server for this ledger.');
    }
    await _store.setString(_kUrl, url);
  }

  /// Saves a successful login.
  Future<void> logIn({
    required String token,
    required String username,
    int? accountId,
  }) async {
    final owner = accountId == null
        ? '$baseUrl|user:$username'
        : '$baseUrl|id:$accountId';
    final savedUser = this.username;
    final savedUrl = _store.getString(_kUrl) ?? defaultBaseUrl;
    final previous =
        _store.getString(_owner) ??
        (savedUser == null ? null : '$savedUrl|user:$savedUser');
    if (previous != null &&
        previous != owner &&
        previous != '$baseUrl|user:$username') {
      throw const NetworkException(
        'This ledger belongs to a different account. Sign in with the original account.',
      );
    }
    await _store.setString(_owner, owner);
    await _store.setString(_kUrl, baseUrl);
    await _store.setString(_kUser, username);
    await _store.setString(_kToken, token);
    // Refresh the remote ledger after authentication.
    await _store.remove(_kLastSync);
    await _store.remove(_kLastError);
  }

  /// Forgets the token (local data stays on the phone).
  Future<void> logOut() async {
    if (username != null && _store.getString(_owner) == null) {
      await _store.setString(_owner, '$baseUrl|user:$username');
    }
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
