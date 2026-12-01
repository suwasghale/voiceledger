import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/models/shared_split.dart';
import 'package:voiceledger/services/api_client.dart';

/// The HTTP layer with `MockClient`: request format, JSON parsing,
/// pagination and every kind of error.
void main() {
  http.Response json(int status, Object body) => http.Response(
    jsonEncode(body),
    status,
    headers: <String, String>{'content-type': 'application/json'},
  );

  ApiClient clientFor(
    MockClientHandler handler, {
    String? token,
    Duration timeout = const Duration(seconds: 10),
  }) => ApiClient(
    client: MockClient(handler),
    baseUrl: 'http://10.0.2.2:8000/',
    token: token,
    timeout: timeout,
  );

  test('normaliseBaseUrl', () {
    expect(
      ApiClient.normaliseBaseUrl(' 10.0.2.2:8000/ '),
      'http://10.0.2.2:8000',
    );
    expect(
      ApiClient.normaliseBaseUrl('https://api.example.com//'),
      'https://api.example.com',
    );
  });

  test('login POSTs JSON and returns the token', () async {
    late http.Request sent;
    final ApiClient api = clientFor((http.Request r) async {
      sent = r;
      return json(200, <String, Object?>{
        'token': 'abc',
        'username': 'suwas',
        'email': 'suwas@example.com',
      });
    });
    final AuthResult result = await api.login(login: 'suwas', password: 'pw');

    expect(sent.method, 'POST');
    expect(sent.url.toString(), 'http://10.0.2.2:8000/api/login');
    expect(sent.headers['Content-Type'], startsWith('application/json'));
    expect(jsonDecode(sent.body), <String, Object?>{
      'login': 'suwas',
      'password': 'pw',
    });
    expect(sent.headers.containsKey('Authorization'), isFalse);
    expect(result.token, 'abc');
    expect(result.username, 'suwas');
  });

  test('a logged-in client sends the token', () async {
    late http.Request sent;
    final ApiClient api = clientFor((http.Request r) async {
      sent = r;
      return json(201, <String, Object?>{'id': 5});
    }, token: 'abc');
    final Map<String, Object?> saved = await api.pushPerson(<String, Object?>{
      'client_uuid': 'u',
      'name': 'Aarav',
    });
    expect(sent.headers['Authorization'], 'Token abc');
    expect(saved['id'], 5);
  });

  test('lists follow "next" links and keep the first server_time', () async {
    final List<String> urls = <String>[];
    final ApiClient api = clientFor((http.Request r) async {
      urls.add(r.url.toString());
      final bool first = !r.url.queryParameters.containsKey('page');
      return json(200, <String, Object?>{
        'count': 3,
        'next': first ? 'http://10.0.2.2:8000/api/expenses?page=2' : null,
        'server_time': first ? '2026-11-30T12:00:00Z' : '2026-11-30T12:00:05Z',
        'results': first
            ? <Object?>[
                <String, Object?>{'id': 1},
                <String, Object?>{'id': 2},
              ]
            : <Object?>[
                <String, Object?>{'id': 3},
              ],
      });
    }, token: 't');

    final Fetched<Map<String, Object?>> all = await api.fetchExpenses(
      since: DateTime.utc(2026, 11, 29),
    );
    expect(all.items.map((Map<String, Object?> e) => e['id']), <int>[1, 2, 3]);
    expect(all.serverTime, DateTime.utc(2026, 11, 30, 12));
    expect(
      Uri.parse(urls.first).queryParameters['updated_since'],
      '2026-11-29T00:00:00.000Z',
    );
    expect(urls.last, 'http://10.0.2.2:8000/api/expenses?page=2');
  });

  test('shared splits are parsed into SharedSplit objects', () async {
    final ApiClient api = clientFor(
      (http.Request r) async => json(200, <String, Object?>{
        'count': 1,
        'next': null,
        'server_time': '2026-11-30T12:00:00Z',
        'results': <Object?>[
          <String, Object?>{
            'id': 7,
            'owner': 'aarav',
            'expense_uuid': 'e',
            'amount_minor': 85000,
            'currency': 'NPR',
            'description': 'lunch and coffee',
            'category': 'Food',
            'date_time': '2026-11-30T07:15:00Z',
            'deleted': false,
            'share_minor': 42500,
            'settled': false,
            'modified': '2026-11-30T07:16:00Z',
          },
        ],
      }),
      token: 't',
    );
    final SharedSplit split = (await api.fetchSharedSplits()).items.single;
    expect(split.owner, 'aarav');
    expect(split.share, const Money(42500));
    expect(split.total, const Money(85000));
    expect(split.dateTime.isUtc, isFalse); // converted to local time
    expect(SharedSplit.fromJson(split.toJson()), split);
  });

  group('errors become ApiExceptions', () {
    Future<void> expectError(
      MockClientHandler handler,
      Matcher matcher, {
      Duration timeout = const Duration(seconds: 10),
    }) => expectLater(
      clientFor(
        handler,
        token: 't',
        timeout: timeout,
      ).pushExpense(<String, Object?>{}),
      throwsA(matcher),
    );

    test('400 → ValidationException with readable messages', () async {
      await expectError(
        (_) async => json(400, <String, Object?>{
          'amount_minor': <String>['Must be at least 1.'],
          'non_field_errors': <String>['Send both lat and lng.'],
        }),
        isA<ValidationException>()
            .having(
              (ValidationException e) => e.fieldErrors['amount_minor'],
              'field',
              <String>['Must be at least 1.'],
            )
            .having(
              (ValidationException e) => e.message,
              'message',
              'amount_minor: Must be at least 1.\nSend both lat and lng.',
            ),
      );
    });

    test('401 → UnauthorizedException', () async {
      await expectError(
        (_) async => json(401, <String, Object?>{'detail': 'Invalid token.'}),
        isA<UnauthorizedException>(),
      );
    });

    test('500 → ServerException with the status', () async {
      await expectError(
        (_) async => http.Response('oops', 500),
        isA<ServerException>().having(
          (ServerException e) => e.statusCode,
          'code',
          500,
        ),
      );
    });

    test('HTML instead of JSON → ServerException', () async {
      await expectError(
        (_) async => http.Response('<html>', 200),
        isA<ServerException>(),
      );
    });

    test('no connection → NetworkException', () async {
      await expectError(
        (http.Request r) async => throw http.ClientException('refused', r.url),
        isA<NetworkException>(),
      );
    });

    test('too slow → NetworkException', () async {
      await expectError(
        (_) => Completer<http.Response>().future, // never answers
        isA<NetworkException>(),
        timeout: const Duration(milliseconds: 10),
      );
    });
  });

  test('register POSTs the new account; withToken adds the header', () async {
    final List<http.Request> sent = <http.Request>[];
    final ApiClient api = clientFor((http.Request r) async {
      sent.add(r);
      return json(201, <String, Object?>{
        'token': 'new',
        'username': 'suwas',
        'email': 'suwas@example.com',
      });
    });
    final AuthResult result = await api.register(
      username: 'suwas',
      email: 'suwas@example.com',
      password: 'pw',
      phone: '98',
    );
    expect(sent.single.url.path, '/api/register');
    expect(jsonDecode(sent.single.body)['phone'], '98');
    expect(result.token, 'new');

    await api.withToken(result.token).setSplitSettled(7, settled: true);
    expect(sent.last.method, 'PATCH');
    expect(sent.last.url.path, '/api/splits/7');
    expect(sent.last.headers['Authorization'], 'Token new');
  });

  test('fetchPeople returns every contact', () async {
    final ApiClient api = clientFor(
      (http.Request r) async => json(200, <String, Object?>{
        'count': 1,
        'next': null,
        'server_time': '2026-12-01T00:00:00Z',
        'results': <Object?>[
          <String, Object?>{'id': 1, 'name': 'Aarav'},
        ],
      }),
      token: 't',
    );
    expect((await api.fetchPeople()).items.single['name'], 'Aarav');
  });

  group('more error shapes', () {
    test('404 → ServerException', () async {
      await expectLater(
        clientFor((_) async => json(404, <String, Object?>{'detail': 'x'}))
            .pushPerson(<String, Object?>{}),
        throwsA(
          isA<ServerException>().having(
            (ServerException e) => e.statusCode,
            'code',
            404,
          ),
        ),
      );
    });

    test('400 with a plain message or a list body is still readable', () async {
      await expectLater(
        clientFor((_) async => json(400, <String, Object?>{'detail': 'Nope.'}))
            .pushPerson(<String, Object?>{}),
        throwsA(
          isA<ValidationException>().having(
            (ValidationException e) => e.message,
            'message',
            'Nope.',
          ),
        ),
      );
      await expectLater(
        clientFor((_) async => json(400, <Object?>['odd']))
            .pushPerson(<String, Object?>{}),
        throwsA(
          isA<ValidationException>().having(
            (ValidationException e) => e.message,
            'message',
            'The server refused the request.',
          ),
        ),
      );
    });
  });
}
