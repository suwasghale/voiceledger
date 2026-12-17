import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/testing.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:voiceledger/data/app_repositories.dart';
import 'package:voiceledger/data/daos/sync_queue_dao.dart';
import 'package:voiceledger/data/database_helper.dart';
import 'package:voiceledger/data/migrations.dart';
import 'package:voiceledger/models/expense.dart';
import 'package:voiceledger/models/expense_draft.dart';
import 'package:voiceledger/models/expense_split.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/models/person.dart';
import 'package:voiceledger/models/sync_operation.dart';
import 'package:voiceledger/services/api_client.dart';
import 'package:voiceledger/services/sync_service.dart';
import 'package:voiceledger/utils/split_calculator.dart';

import '../fakes/fake_api_server.dart';
import '../helpers/test_database.dart';

/// Offline-first sync with the real SQLite database and a fake server.
void main() {
  late DatabaseHelper db;
  late AppRepositories repos;
  late FakeApiServer server;
  late SyncService sync;

  setUp(() {
    db = newTestDatabase();
    repos = AppRepositories.sqlite(db);
    server = FakeApiServer();
    sync = SyncService(
      api: ApiClient(
        client: MockClient(server.handle),
        baseUrl: 'http://10.0.2.2:8000',
        token: FakeApiServer.token,
      ),
      repositories: repos,
    );
  });
  tearDown(() => db.close());

  Future<int> queueLength() => repos.sync.pendingCount();

  ExpenseDraft lunch({Map<int, int> shares = const <int, int>{}}) =>
      ExpenseDraft(
        amount: const Money(85000),
        categoryId: 1,
        dateTime: DateTime(2026, 11, 30, 13),
        description: 'lunch',
        shares: shares,
      );

  group('push', () {
    test('sends the contact first, then the expense with its split', () async {
      final Person aarav = await repos.people.add(
        name: 'Aarav',
        email: 'aarav@example.com',
      );
      final Expense e = await repos.expenses.add(
        lunch(shares: <int, int>{aarav.id!: 42500}),
      );
      expect(await queueLength(), 2);

      final ({int sent, int failed}) result = await sync.push();

      expect(result, (sent: 2, failed: 0));
      expect(server.calls, <String>['POST /api/people', 'POST /api/expenses']);
      final Map<String, Object?> body = server.expenses[e.uuid]!;
      expect(body['category'], 'Food');
      expect(body['splits'], <Object?>[
        <String, Object?>{
          'person_uuid': aarav.uuid,
          'share_minor': 42500,
          'settled': false,
        },
      ]);
      expect(await queueLength(), 0);
      expect((await repos.expenses.getById(e.id!))!.remoteId, isNotNull);
      expect((await repos.people.getById(aarav.id!))!.remoteId, isNotNull);
    });

    test('an expense changed three times offline is sent once', () async {
      Expense e = await repos.expenses.add(lunch());
      e = await repos.expenses.update(e.copyWith(description: 'lunch!'));
      await repos.expenses.update(e.copyWith(description: 'big lunch'));
      expect(await queueLength(), 3);

      await sync.push();

      expect(server.calls, <String>['POST /api/expenses']);
      expect(server.expenses[e.uuid]!['description'], 'big lunch');
      expect(await queueLength(), 0);
    });

    test('offline: nothing is lost, the attempt is recorded', () async {
      await repos.expenses.add(lunch());
      server.offline = true;

      await expectLater(sync.push(), throwsA(isA<NetworkException>()));

      final List<SyncOperation> waiting = await SyncQueueDao(await db.database)
          .pending();
      expect(waiting, hasLength(1));
      expect(waiting.single.attempts, 1);
      expect(waiting.single.lastError, contains('Cannot reach the server'));
    });

    test('a refused change is kept, the others still go', () async {
      final Expense bad = await repos.expenses.add(lunch());
      await repos.expenses.add(lunch());
      server.refuse.add(bad.uuid);

      final ({int sent, int failed}) result = await sync.push();

      expect(result, (sent: 1, failed: 1));
      expect(await queueLength(), 1);
    });

    test('expense paid by someone else is sent without splits', () async {
      final Person sita = await repos.people.add(name: 'Sita');
      final Expense e = await repos.expenses.add(
        ExpenseDraft(
          amount: const Money(60000),
          categoryId: 3,
          dateTime: DateTime(2026, 11, 30),
          paidByPersonId: sita.id,
          shares: <int, int>{sita.id!: 30000},
        ),
      );
      await sync.push();
      expect(server.expenses[e.uuid]!['splits'], isEmpty);
    });
  });

  group('pull', () {
    Map<String, Object?> remoteExpense({
      String uuid = '6f1c2d3e-0000-4000-8000-000000000001',
      String description = 'dinner on my tablet',
      String updatedAt = '2026-11-30T10:00:00.000Z',
      List<Object?> splits = const <Object?>[],
    }) => <String, Object?>{
      'id': 55,
      'client_uuid': uuid,
      'amount_minor': 120000,
      'currency': 'NPR',
      'description': description,
      'category': 'Food',
      'payment_method': 'card',
      'date_time': '2026-11-30T09:00:00.000Z',
      'lat': null,
      'lng': null,
      'is_recurring': false,
      'deleted': false,
      'updated_at': updatedAt,
      'splits': splits,
    };

    test('my expense from another phone is added, with its split', () async {
      final Person aarav = await repos.people.add(name: 'Aarav');
      server.expenses['x'] = remoteExpense(
        splits: <Object?>[
          <String, Object?>{
            'person_uuid': aarav.uuid,
            'share_minor': 60000,
            'settled': false,
          },
        ],
      );

      final ({int received, int shared, DateTime? serverTime}) result =
          await sync.pull();

      expect(result.received, 1);
      expect(result.serverTime, DateTime.utc(2026, 11, 30, 12));
      final Expense e = (await repos.expenses.list()).single;
      expect(e.description, 'dinner on my tablet');
      expect(e.remoteId, 55);
      expect(await repos.expenses.splitsFor(e.id!), <ExpenseSplit>[
        ExpenseSplit(expenseId: e.id!, personId: aarav.id!, shareMinor: 60000),
      ]);
      // Data from the server is not queued to be sent back.
      expect(await queueLength(), 1); // only Aarav's own insert
    });

    test('last write wins: newer replaces, older is ignored', () async {
      server.expenses['x'] = remoteExpense();
      await sync.pull();

      server.expenses['x'] = remoteExpense(
        description: 'newer',
        updatedAt: '2026-11-30T11:00:00.000Z',
      );
      await sync.pull();
      expect((await repos.expenses.list()).single.description, 'newer');

      server.expenses['x'] = remoteExpense(
        description: 'older',
        updatedAt: '2026-11-30T09:30:00.000Z',
      );
      final ({int received, int shared, DateTime? serverTime}) result =
          await sync.pull();
      expect(result.received, 0);
      expect((await repos.expenses.list()).single.description, 'newer');
    });

    test('a split shared with me becomes "I owe aarav my share"', () async {
      server.shared.add(<String, Object?>{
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
      });

      await sync.pull();
      await sync.pull(); // twice: still one copy

      final Expense e = (await repos.expenses.list()).single;
      expect(e.sharedFrom, 'aarav');
      expect(e.amount, const Money(42500)); // my share is what I spent
      final Person aarav = (await repos.people.findByName('aarav'))!;
      expect(e.paidByPersonId, aarav.id);
      final List<ExpenseSplit> splits = await repos.expenses.splitsFor(e.id!);
      expect(
        SplitCalculator.balances(
          <({Expense expense, List<ExpenseSplit> splits})>[
            (expense: e, splits: splits),
          ],
        ),
        <int, Money>{aarav.id!: const Money(-42500)}, // I owe Aarav Rs 425
      );
      expect(await queueLength(), 0);

      // Paying it back on this phone → PATCH on the next push.
      await repos.expenses.setSettled(
        expenseId: e.id!,
        personId: aarav.id!,
        settled: true,
      );
      await sync.push();
      expect(server.calls.last, 'PATCH /api/splits/7 {"settled":true}');
      expect(server.expenses, isEmpty); // never uploaded as my expense
    });

    test('run() pushes, then pulls', () async {
      await repos.expenses.add(lunch());
      final SyncReport report = await sync.run();
      expect(report.sent, 1);
      expect(report.serverTime, isNotNull);
      expect(server.calls.first, 'POST /api/expenses');
      expect(server.calls.skip(1), <String>[
        'GET /api/people',
        'GET /api/expenses',
        'GET /api/splits',
      ]);
    });

    test('since → ?updated_since=', () async {
      await sync.pull(since: DateTime.utc(2026, 11, 29, 8));
      expect(
        server.calls.first,
        'GET /api/people?updated_since=2026-11-29T08%3A00%3A00.000Z',
      );
    });
  });

  test('migration v1 → v2 keeps existing data and adds shared_from', () async {
    sqfliteFfiInit();
    final Directory dir = await Directory.systemTemp.createTemp('vl_mig');
    addTearDown(() => dir.delete(recursive: true));
    final String path = p.join(dir.path, 'old.db');

    // An "old app" database at version 1 with one expense in it.
    final Database old = await databaseFactoryFfiNoIsolate.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (Database d, int v) => Migrations.onCreate(d, 1),
      ),
    );
    await old.insert('expense', <String, Object?>{
      'uuid': 'old-1',
      'amount_minor': 5000,
      'category_id': 1,
      'date_time': '2026-01-01T00:00:00.000Z',
      'created_at': '2026-01-01T00:00:00.000Z',
      'updated_at': '2026-01-01T00:00:00.000Z',
    });
    await old.close();

    // The new app opens it: onUpgrade runs step 2 only.
    final DatabaseHelper upgraded = newTestDatabase(path: path);
    final Database d = await upgraded.database;
    expect(await d.getVersion(), Migrations.latest);
    final List<Map<String, Object?>> columns = await d.rawQuery(
      'PRAGMA table_info(expense)',
    );
    expect(
      columns.map((Map<String, Object?> c) => c['name']),
      contains('shared_from'),
    );
    final List<Map<String, Object?>> rows = await d.query('expense');
    expect(rows.single['uuid'], 'old-1');
    expect(rows.single['shared_from'], isNull);
    await upgraded.close();
  });
}
