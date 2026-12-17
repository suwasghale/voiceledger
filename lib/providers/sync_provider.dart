import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier, VoidCallback;
import 'package:http/http.dart' as http;

import '../data/app_repositories.dart';
import '../models/shared_split.dart';
import '../services/api_client.dart';
import '../services/sync_service.dart';
import '../services/sync_session.dart';

/// Account and sync state for the UI (Sync screen, Settings tile).
///
/// It owns the [SyncSession] (token, server address, last sync) and runs
/// [SyncService]. Every method that talks to the server is `async` and
/// the screen shows a spinner while [busy] is true.
class SyncProvider extends ChangeNotifier {
  /// Creates the provider. With [autoSync], a logged-in user is synced
  /// once at start-up (quietly: errors only show on the Sync screen).
  SyncProvider({
    required this._session, // callers write `session:`
    required this._client,
    required this._repositories,
    this.onDataChanged,
    bool autoSync = true,
  }) {
    unawaited(refreshPending());
    if (autoSync && isLoggedIn) unawaited(syncNow());
  }

  final SyncSession _session;
  final http.Client _client;
  final AppRepositories _repositories;

  /// Called after a sync brought new data, so lists reload.
  final VoidCallback? onDataChanged;

  bool _busy = false;
  int _pending = 0;
  SyncReport? _lastReport;

  /// True while talking to the server.
  bool get busy => _busy;

  /// Local changes not sent yet.
  int get pending => _pending;

  /// Logged in?
  bool get isLoggedIn => _session.isLoggedIn;

  /// Logged-in username.
  String? get username => _session.username;

  /// Server address.
  String get baseUrl => _session.baseUrl;

  /// Server time of the last good sync.
  DateTime? get lastSync => _session.lastSync;

  /// Why the last sync failed, or null.
  String? get lastError => _session.lastError;

  /// What the last sync in this session did.
  SyncReport? get lastReport => _lastReport;

  /// A client for the current server, logged in when possible.
  ApiClient get api => ApiClient(
    client: _client,
    baseUrl: _session.baseUrl,
    token: isLoggedIn ? _session.token : null,
  );

  int _seenRevision = -1;

  /// Called when local data changed: refresh the "waiting" count.
  void localRevision(int revision) {
    if (revision == _seenRevision) return;
    _seenRevision = revision;
    unawaited(refreshPending());
  }

  /// Re-reads the number of waiting changes.
  Future<void> refreshPending() async {
    _pending = await _repositories.sync.pendingCount();
    notifyListeners();
  }

  /// Saves a new server address.
  Future<void> setBaseUrl(String url) async {
    await _session.setBaseUrl(ApiClient.normaliseBaseUrl(url));
    notifyListeners();
  }

  /// Logs in, then syncs. Throws [ApiException] (the screen shows it).
  Future<void> login({required String login, required String password}) =>
      _authenticate(() => api.login(login: login, password: password));

  /// Creates an account, then syncs. Throws [ApiException].
  Future<void> register({
    required String username,
    required String email,
    required String password,
    String phone = '',
  }) => _authenticate(
    () => _session.hasOwner
        ? throw const NetworkException(
            'Sign back into the original account for this ledger.',
          )
        : api.register(
            username: username,
            email: email,
            password: password,
            phone: phone,
          ),
  );

  Future<void> _authenticate(Future<AuthResult> Function() call) async {
    if (_busy || isLoggedIn || !SyncSession.enabled) return;
    _setBusy(true);
    try {
      final AuthResult result = await call();
      await _session.logIn(
        token: result.token,
        username: result.username,
        accountId: result.accountId,
      );
    } finally {
      _setBusy(false);
    }
    // First sync: upload everything made offline, download the rest.
    await syncNow();
  }

  /// Require the current password before deleting cloud records.
  Future<void> deleteAccount(String password) async {
    if (_busy || !isLoggedIn) return;
    _setBusy(true);
    try {
      await api.deleteAccount(password);
      await _session.logOut();
      _lastReport = null;
    } finally {
      _setBusy(false);
    }
  }

  /// Forgets the login. Local data stays.
  Future<void> logout() async {
    if (_busy) return;
    await _session.logOut();
    _lastReport = null;
    notifyListeners();
  }

  /// Pushes waiting changes and pulls new ones. Never throws: the result
  /// (or error) is stored for the UI. Returns null when it did not run.
  Future<SyncReport?> syncNow() async {
    if (_busy || !isLoggedIn) return null;
    _setBusy(true);
    try {
      final SyncReport report = await SyncService(
        api: api,
        repositories: _repositories,
      ).run(since: _session.lastSync);
      _lastReport = report;
      await _session.recordSync(serverTime: report.serverTime);
      if (report.received + report.shared > 0 || report.sent > 0) {
        onDataChanged?.call();
      }
      return report;
    } on UnauthorizedException catch (e) {
      // The token was revoked: ask for a new login.
      await _session.logOut();
      await _session.recordSync(error: e.message);
      return null;
    } on ApiException catch (e) {
      await _session.recordSync(error: e.message);
      return null;
    } on Object catch (e) {
      await _session.recordSync(error: 'Sync failed: $e');
      return null;
    } finally {
      await refreshPending();
      _setBusy(false);
    }
  }

  /// Live list of splits shared with me (for the FutureBuilder on the
  /// Sync screen). Throws [ApiException] so the screen can show the error.
  Future<List<SharedSplit>> fetchShared() async =>
      (await api.fetchSharedSplits()).items;

  void _setBusy(bool value) {
    _busy = value;
    notifyListeners();
  }

  bool _disposed = false;

  // Server answers can arrive after the screen (and provider) are gone.
  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
