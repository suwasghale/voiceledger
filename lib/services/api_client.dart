import 'dart:async';
import 'dart:convert';
import 'dart:io' show SocketException;

import 'package:http/http.dart' as http;

import '../models/shared_split.dart';

/// Something went wrong talking to the server.
///
/// A *sealed* class: the only subclasses are the four below, so a
/// `switch` over an [ApiException] can handle every case and the compiler
/// checks that none is forgotten.
sealed class ApiException implements Exception {
  const ApiException(this.message);

  /// A sentence the app can show to the user.
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// The server could not be reached (no internet, wrong address, server
/// switched off, timeout). Local data is safe; try again later.
final class NetworkException extends ApiException {
  /// Creates the exception.
  const NetworkException([
    super.message =
        'Cannot reach the server. Check the address and your '
        'connection.',
  ]);
}

/// HTTP 401: the saved token is no longer valid – log in again.
final class UnauthorizedException extends ApiException {
  /// Creates the exception.
  const UnauthorizedException([
    super.message = 'Your session has expired. Please log in again.',
  ]);
}

/// HTTP 400: the server refused the data. [fieldErrors] says why, per
/// field, e.g. `{'username': ['This username is taken.']}`.
final class ValidationException extends ApiException {
  /// Creates the exception from the server's error JSON.
  ValidationException(this.fieldErrors) : super(_describe(fieldErrors));

  /// Messages per field (`non_field_errors` = about the whole request).
  final Map<String, List<String>> fieldErrors;

  static String _describe(Map<String, List<String>> errors) => errors.entries
      .map(
        (MapEntry<String, List<String>> e) =>
            e.key == 'non_field_errors' || e.key == 'detail'
            ? e.value.join(' ')
            : '${e.key}: ${e.value.join(' ')}',
      )
      .join('\n');
}

/// Any other unexpected answer (HTTP 5xx, 404, invalid JSON…).
final class ServerException extends ApiException {
  /// Creates the exception.
  const ServerException(this.statusCode, String message) : super(message);

  /// The HTTP status code, e.g. 500.
  final int statusCode;
}

/// What register and login return.
typedef AuthResult = ({
  String token,
  String username,
  String email,
  int? accountId,
});

/// All rows of a paginated list plus the server's clock at the start.
typedef Fetched<T> = ({List<T> items, DateTime? serverTime});

/// Talks to the VoiceLedger Django REST API with the official `http`
/// package (syllabus unit 5: HTTP GET/POST, JSON, async/await, errors).
///
/// * Every request and response body is **JSON**.
/// * After login, every request carries `Authorization: Token <key>`.
/// * Failures are turned into the [ApiException] types above, so the rest
///   of the app never sees raw HTTP details.
///
/// The [http.Client] is passed in: the app uses a real one, tests use
/// `MockClient` from `package:http/testing.dart`, which answers like a
/// fake server without any network.
class ApiClient {
  /// Creates a client for the server at [baseUrl], e.g.
  /// `http://10.0.2.2:8000` (how the Android emulator reaches the laptop).
  ApiClient({
    required this._client, // callers write `client:`
    required String baseUrl,
    this.token,
    this.timeout = const Duration(seconds: 10),
  }) : baseUrl = normaliseBaseUrl(baseUrl);

  final http.Client _client;

  /// Server address without a trailing slash.
  final String baseUrl;

  /// The login token, or null before logging in.
  final String? token;

  /// How long to wait for an answer before giving up.
  final Duration timeout;

  /// The same client, logged in with [token].
  ApiClient withToken(String? token) => ApiClient(
    client: _client,
    baseUrl: baseUrl,
    token: token,
    timeout: timeout,
  );

  /// Removes spaces and a trailing `/`; adds `http://` if missing.
  static String normaliseBaseUrl(String url) {
    String clean = url.trim();
    while (clean.endsWith('/')) {
      clean = clean.substring(0, clean.length - 1);
    }
    if (clean.isNotEmpty && !clean.contains('://')) clean = 'http://$clean';
    return clean;
  }

  // ------------------------------------------------------------ accounts ---

  /// POST /api/register → a new account and its token.
  Future<AuthResult> register({
    required String username,
    required String email,
    required String password,
    String phone = '',
  }) async => _auth(
    await _send(
      'POST',
      '/api/register',
      body: <String, Object?>{
        'username': username,
        'email': email,
        'password': password,
        'phone': phone,
      },
    ),
  );

  /// POST /api/login with a username *or* e-mail.
  Future<AuthResult> login({
    required String login,
    required String password,
  }) async => _auth(
    await _send(
      'POST',
      '/api/login',
      body: <String, Object?>{'login': login, 'password': password},
    ),
  );

  /// Permanently delete the authenticated server account after reauthentication.
  Future<void> deleteAccount(String password) async {
    await _send('DELETE', '/api/me', body: {'password': password});
  }

  AuthResult _auth(Object? json) {
    final Map<String, Object?> map = _asMap(json);
    return (
      accountId: map['id'] as int?,
      token: map['token']! as String,
      username: map['username']! as String,
      email: map['email'] as String? ?? '',
    );
  }

  // ---------------------------------------------------------------- push ---

  /// POST /api/people – creates or updates a contact (by `client_uuid`).
  Future<Map<String, Object?>> pushPerson(Map<String, Object?> json) async =>
      _asMap(await _send('POST', '/api/people', body: json));

  /// POST /api/expenses – creates or updates an expense (by `client_uuid`).
  Future<Map<String, Object?>> pushExpense(Map<String, Object?> json) async =>
      _asMap(await _send('POST', '/api/expenses', body: json));

  /// PATCH /api/splits/{id} – marks a split shared with me as paid back.
  Future<Map<String, Object?>> setSplitSettled(
    int id, {
    required bool settled,
  }) async => _asMap(
    await _send(
      'PATCH',
      '/api/splits/$id',
      body: <String, Object?>{'settled': settled},
    ),
  );

  // ---------------------------------------------------------------- pull ---

  /// GET /api/people (all pages), optionally only changes since [since].
  Future<Fetched<Map<String, Object?>>> fetchPeople({DateTime? since}) =>
      _fetchAll('/api/people', since);

  /// GET /api/expenses (all pages), optionally only changes since [since].
  Future<Fetched<Map<String, Object?>>> fetchExpenses({DateTime? since}) =>
      _fetchAll('/api/expenses', since);

  /// GET /api/splits: expenses other users split with me, parsed into
  /// [SharedSplit] objects.
  Future<Fetched<SharedSplit>> fetchSharedSplits({DateTime? since}) async {
    final Fetched<Map<String, Object?>> raw = await _fetchAll(
      '/api/splits',
      since,
    );
    return (
      items: raw.items.map(SharedSplit.fromJson).toList(),
      serverTime: raw.serverTime,
    );
  }

  /// Follows the `next` links of a paginated list until the last page.
  Future<Fetched<Map<String, Object?>>> _fetchAll(
    String path,
    DateTime? since,
  ) async {
    final List<Map<String, Object?>> items = <Map<String, Object?>>[];
    DateTime? serverTime;
    Uri? next = _uri(path, <String, String>{
      'updated_since': ?since?.toUtc().toIso8601String(),
    });
    while (next != null) {
      final Map<String, Object?> page = _asMap(
        await _send('GET', '', url: next),
      );
      // The first page's server time is the safe "last sync" moment.
      serverTime ??= DateTime.tryParse(page['server_time'] as String? ?? '');
      for (final Object? item in page['results']! as List<Object?>) {
        items.add(_asMap(item));
      }
      final String? link = page['next'] as String?;
      next = link == null ? null : Uri.parse(link);
      if (next != null &&
          (!next.hasAuthority || next.origin != Uri.parse(baseUrl).origin)) {
        throw const ServerException(400, 'Invalid pagination origin.');
      }
    }
    return (items: items, serverTime: serverTime);
  }

  // ------------------------------------------------------------- helpers ---

  Uri _uri(String path, [Map<String, String>? query]) {
    final Uri uri = Uri.parse('$baseUrl$path');
    return query == null || query.isEmpty
        ? uri
        : uri.replace(queryParameters: query);
  }

  /// Sends one request and returns the decoded JSON (or throws).
  Future<Object?> _send(
    String method,
    String path, {
    Map<String, Object?>? body,
    Uri? url,
  }) async {
    final http.Request request = http.Request(method, url ?? _uri(path))
      ..headers['Accept'] = 'application/json';
    final String? key = token;
    if (key != null) request.headers['Authorization'] = 'Token $key';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }

    final http.Response response;
    try {
      // `await` pauses here until the server answers – without freezing
      // the UI – or the timeout fires.
      final http.StreamedResponse streamed = await _client
          .send(request)
          .timeout(timeout);
      response = await http.Response.fromStream(streamed);
    } on TimeoutException {
      throw const NetworkException('The server took too long to answer.');
    } on SocketException {
      throw const NetworkException();
    } on http.ClientException {
      throw const NetworkException();
    }

    final Object? json = _decode(response);
    return switch (response.statusCode) {
      >= 200 && < 300 => json,
      400 => throw ValidationException(_fieldErrors(json)),
      401 || 403 => throw const UnauthorizedException(),
      final int code => throw ServerException(
        code,
        'The server answered with an error ($code). Try again later.',
      ),
    };
  }

  static Object? _decode(http.Response response) {
    // bodyBytes + utf8: correct for "रु" and other non-ASCII text.
    final String text = utf8.decode(response.bodyBytes);
    if (text.trim().isEmpty) return null;
    try {
      return jsonDecode(text);
    } on FormatException {
      throw ServerException(
        response.statusCode,
        'The server did not answer with JSON. Is the address right?',
      );
    }
  }

  /// DRF errors look like `{"field": ["msg", …]}` or `{"detail": "msg"}`.
  static Map<String, List<String>> _fieldErrors(Object? json) {
    if (json is! Map<String, Object?>) {
      return <String, List<String>>{
        'detail': <String>['The server refused the request.'],
      };
    }
    return <String, List<String>>{
      for (final MapEntry<String, Object?> e in json.entries)
        e.key: switch (e.value) {
          final List<Object?> list => <String>[
            for (final Object? m in list) '$m',
          ],
          final Object? other => <String>['$other'],
        },
    };
  }

  static Map<String, Object?> _asMap(Object? json) {
    if (json is Map<String, Object?>) return json;
    throw const ServerException(200, 'Unexpected answer from the server.');
  }
}
