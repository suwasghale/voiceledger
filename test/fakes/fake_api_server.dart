import 'dart:convert';

import 'package:http/http.dart' as http;

/// A tiny in-memory imitation of our Django API, for `MockClient`.
///
/// It behaves like the real endpoints closely enough for the app's tests:
/// token check, upsert by `client_uuid`, one-page lists with
/// `server_time`, splits shared with me, PATCH settled. The real server
/// has its own tests in `backend/api/tests/`.
class FakeApiServer {
  /// Creates the server with one account.
  FakeApiServer({this.username = 'suwas', this.password = 'Str0ng-pass-123'});

  /// The only account.
  final String username;

  /// Its password.
  final String password;

  /// The token handed out at login.
  static const String token = 'tok-123';

  /// Contacts by `client_uuid`.
  final Map<String, Map<String, Object?>> people =
      <String, Map<String, Object?>>{};

  /// Expenses by `client_uuid`.
  final Map<String, Map<String, Object?>> expenses =
      <String, Map<String, Object?>>{};

  /// What `GET /api/splits` returns.
  final List<Map<String, Object?>> shared = <Map<String, Object?>>[];

  /// Every call, e.g. `POST /api/people`, `PATCH /api/splits/7 {…}`.
  final List<String> calls = <String>[];

  /// When true, every request fails like a dead network.
  bool offline = false;

  /// Expense UUIDs the server refuses with HTTP 400.
  final Set<String> refuse = <String>{};

  /// The time reported as `server_time`.
  String serverTime = '2026-11-30T12:00:00.000Z';

  int _nextId = 100;

  /// The `MockClientHandler`.
  Future<http.Response> handle(http.Request request) async {
    if (offline) throw http.ClientException('offline', request.url);
    final String path = request.url.path;
    final String method = request.method;
    final Map<String, Object?> body = request.body.isEmpty
        ? <String, Object?>{}
        : jsonDecode(request.body) as Map<String, Object?>;
    calls.add(
      '$method $path'
      '${request.url.hasQuery ? '?${request.url.query}' : ''}'
      '${method == 'PATCH' ? ' ${request.body}' : ''}',
    );

    if (method == 'POST' && path == '/api/login') {
      final bool ok = body['login'] == username && body['password'] == password;
      return ok
          ? _json(200, _auth)
          : _json(400, <String, Object?>{
              'non_field_errors': <String>[
                'Wrong username/e-mail or password.',
              ],
            });
    }
    if (method == 'POST' && path == '/api/register') {
      if (body['username'] == username) {
        return _json(400, <String, Object?>{
          'username': <String>['This username is taken.'],
        });
      }
      return _json(201, <String, Object?>{
        ..._auth,
        'username': body['username'],
      });
    }
    if (request.headers['Authorization'] != 'Token $token') {
      return _json(401, <String, Object?>{'detail': 'Invalid token.'});
    }

    switch ((method, path)) {
      case ('POST', '/api/people'):
        return _upsert(people, body);
      case ('POST', '/api/expenses'):
        if (refuse.contains(body['client_uuid'])) {
          return _json(400, <String, Object?>{
            'amount_minor': <String>[
              'Ensure this value is greater than or equal to 1.',
            ],
          });
        }
        return _upsert(expenses, body);
      case ('GET', '/api/people'):
        return _page(people.values.toList());
      case ('GET', '/api/expenses'):
        return _page(expenses.values.toList());
      case ('GET', '/api/splits'):
        return _page(shared);
      case ('PATCH', final String p) when p.startsWith('/api/splits/'):
        final int id = int.parse(p.split('/').last);
        final Map<String, Object?> split = shared.firstWhere(
          (Map<String, Object?> s) => s['id'] == id,
        );
        split['settled'] = body['settled'];
        return _json(200, split);
    }
    return _json(404, <String, Object?>{'detail': 'Not found.'});
  }

  Map<String, Object?> get _auth => <String, Object?>{
    'token': token,
    'username': username,
    'email': '$username@example.com',
  };

  http.Response _upsert(
    Map<String, Map<String, Object?>> table,
    Map<String, Object?> body,
  ) {
    final String uuid = body['client_uuid']! as String;
    final Map<String, Object?>? old = table[uuid];
    table[uuid] = <String, Object?>{...body, 'id': old?['id'] ?? _nextId++};
    return _json(old == null ? 201 : 200, table[uuid]!);
  }

  http.Response _page(List<Map<String, Object?>> rows) =>
      _json(200, <String, Object?>{
        'count': rows.length,
        'next': null,
        'previous': null,
        'server_time': serverTime,
        'results': rows,
      });

  static http.Response _json(int status, Object body) => http.Response(
    jsonEncode(body),
    status,
    headers: <String, String>{'content-type': 'application/json'},
  );
}
