import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/data/app_repositories.dart';
import 'package:voiceledger/data/database_helper.dart';
import 'package:voiceledger/data/expense_query.dart';
import 'package:voiceledger/data/repositories/sync_repository.dart';
import 'package:voiceledger/models/expense.dart';
import 'package:voiceledger/models/expense_draft.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/models/person.dart';
import 'package:voiceledger/models/shared_split.dart';
import 'package:voiceledger/models/sync_operation.dart';

import '../helpers/test_database.dart';

/// Every branch of merging server data into the real SQLite database.
void main() {
  late DatabaseHelper db;
  late AppRepositories repos;
  late SyncRepository sync;

  setUp(() {
    db = newTestDatabase();
    repos = AppRepositories.sqlite(db);
    sync = repos.sync;
  });
  tearDown(() => db.close());

  group('mergePerson', () {
    const Person remote = Person(
      uuid: '11111111-1111-4111-8111-111111111111',
      name: 'Aarav',
      email: 'aarav@example.com',
      remoteId: 3,
    );

    test('new → inserted, same again → unchanged, changed → updated', () async {
      expect(await sync.mergePerson(remote), MergeResult.inserted);
      expect(await sync.mergePerson(remote), MergeResult.unchanged);
      expect(
        await sync.mergePerson(remote.copyWith(name: 'Aarav K')),
        MergeResult.updated,
      );
      final Person saved = (await repos.people.getAll()).single;
      expect(saved.name, 'Aarav K');
      expect(saved.remoteId, 3);
      // Merging is not a local change: nothing to send back.
      expect(await sync.pendingCount(), 0);
    });

    test('keeps the known remote id when the server omits it', () async {
      await sync.mergePerson(remote);
      await sync.mergePerson(
        const Person(uuid: '11111111-1111-4111-8111-111111111111', name: 'A'),
      );
      expect((await repos.people.getAll()).single.remoteId, 3);
    });
  });

  group('mergeExpense', () {
    Expense remoteExpense({bool deleted = false}) => Expense(
      uuid: '22222222-2222-4222-8222-222222222222',
      amount: const Money(5000),
      categoryId: 1,
      dateTime: DateTime.utc(2026, 12, 1),
      createdAt: DateTime.utc(2026, 12, 1),
      updatedAt: DateTime.utc(2026, 12, 1, 1),
      deleted: deleted,
      remoteId: 8,
    );

    test('deleted on the server and never seen here → skipped', () async {
      expect(
        await sync.mergeExpense(
          remoteExpense(deleted: true),
          const <RemoteShare>[],
        ),
        MergeResult.skipped,
      );
      expect(
        await repos.expenses.list(const ExpenseQuery(includeDeleted: true)),
        isEmpty,
      );
    });

    test('a later deletion hides the local copy', () async {
      await sync.mergeExpense(remoteExpense(), const <RemoteShare>[]);
      final Expense deleted = remoteExpense(deleted: true);
      final Expense newer = Expense(
        uuid: deleted.uuid,
        amount: deleted.amount,
        categoryId: 1,
        dateTime: deleted.dateTime,
        createdAt: deleted.createdAt,
        updatedAt: DateTime.utc(2026, 12, 1, 2),
        deleted: true,
      );
      expect(
        await sync.mergeExpense(newer, const <RemoteShare>[]),
        MergeResult.updated,
      );
      expect(await repos.expenses.list(), isEmpty);
    });

    test('shares for unknown contacts are left out', () async {
      await sync.mergeExpense(remoteExpense(), const <RemoteShare>[
        (personUuid: 'nobody', shareMinor: 100, settled: false),
      ]);
      final Expense e = (await repos.expenses.list()).single;
      expect(await repos.expenses.splitsFor(e.id!), isEmpty);
    });
  });

  group('mergeShared', () {
    SharedSplit split({bool deleted = false, int share = 42500}) => SharedSplit(
      id: 7,
      owner: 'aarav',
      total: const Money(85000),
      share: Money(share),
      description: 'lunch',
      category: 'Food',
      dateTime: DateTime.utc(2026, 12, 1, 7),
      modified: DateTime.utc(2026, 12, 1, 8),
      deleted: deleted,
    );

    test('deleted or zero share and not here yet → skipped', () async {
      expect(
        await sync.mergeShared(split(deleted: true), categoryId: 1),
        MergeResult.skipped,
      );
      expect(
        await sync.mergeShared(split(share: 0), categoryId: 1),
        MergeResult.skipped,
      );
      expect(await repos.people.getAll(), isEmpty);
    });

    test('owner deletes it later → hidden here too', () async {
      await sync.mergeShared(split(), categoryId: 1);
      expect(
        await sync.mergeShared(split(deleted: true), categoryId: 1),
        MergeResult.updated,
      );
      expect(await repos.expenses.list(), isEmpty);
    });

    test('reuses an existing contact with the same name', () async {
      final Person aarav = await repos.people.add(name: 'Aarav');
      await sync.mergeShared(split(), categoryId: 1);
      expect(await repos.people.getAll(), hasLength(1));
      expect((await repos.expenses.list()).single.paidByPersonId, aarav.id);
    });

    test('a shared copy is never overwritten by mergeExpense', () async {
      await sync.mergeShared(split(), categoryId: 1);
      final Expense shared = (await repos.expenses.list()).single;
      final Expense impostor = Expense(
        uuid: shared.uuid,
        amount: const Money(1),
        categoryId: 1,
        dateTime: shared.dateTime,
        createdAt: shared.createdAt,
        updatedAt: DateTime.utc(2030),
      );
      expect(
        await sync.mergeExpense(impostor, const <RemoteShare>[]),
        MergeResult.skipped,
      );
    });
  });

  test('markFailed keeps the change; markSent removes it', () async {
    await repos.expenses.add(
      ExpenseDraft(
        amount: const Money(100),
        categoryId: 1,
        dateTime: DateTime(2026, 12, 1),
      ),
    );
    final SyncOperation op = (await sync.pending()).single;
    await sync.markFailed(op.id!, 'offline');
    final SyncOperation failed = (await sync.pending()).single;
    expect(failed.attempts, 1);
    expect(failed.lastError, 'offline');
    await sync.markSent(op.id!);
    expect(await sync.pendingCount(), 0);
  });
}
