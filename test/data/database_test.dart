import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:voiceledger/data/daos/expense_dao.dart';
import 'package:voiceledger/data/daos/split_dao.dart';
import 'package:voiceledger/data/daos/sync_queue_dao.dart';
import 'package:voiceledger/data/data_exceptions.dart';
import 'package:voiceledger/data/database_helper.dart';
import 'package:voiceledger/data/expense_query.dart';
import 'package:voiceledger/data/migrations.dart';
import 'package:voiceledger/data/repositories/sqlite_budget_repository.dart';
import 'package:voiceledger/data/repositories/sqlite_category_repository.dart';
import 'package:voiceledger/data/repositories/sqlite_expense_repository.dart';
import 'package:voiceledger/data/repositories/sqlite_person_repository.dart';
import 'package:voiceledger/models/budget.dart';
import 'package:voiceledger/models/category.dart';
import 'package:voiceledger/models/expense.dart';
import 'package:voiceledger/models/expense_draft.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/models/person.dart';
import 'package:voiceledger/models/sync_operation.dart';

import '../helpers/test_database.dart';

/// Tests that only make sense for the real SQLite database: schema,
/// foreign keys, CHECK constraints, transactions and migrations.
void main() {
  late DatabaseHelper helper;
  late SqliteExpenseRepository expenses;
  late SqliteCategoryRepository categories;
  late SqlitePersonRepository people;
  late SqliteBudgetRepository budgets;
  late int foodId;

  setUp(() async {
    helper = newTestDatabase();
    expenses = SqliteExpenseRepository(helper, clock: () => testNow);
    categories = SqliteCategoryRepository(helper);
    people = SqlitePersonRepository(helper, clock: () => testNow);
    budgets = SqliteBudgetRepository(helper);
    foodId = (await categories.getByName('food'))!.id!;
  });
  tearDown(() => helper.close());

  ExpenseDraft draft({
    int amount = 1000,
    int? category,
    int? paidBy,
    String description = 'test',
    Map<int, int> shares = const <int, int>{},
  }) => ExpenseDraft(
    amount: Money(amount),
    categoryId: category ?? foodId,
    dateTime: testNow,
    paidByPersonId: paidBy,
    description: description,
    shares: shares,
  );

  group('schema (migration v1)', () {
    test('creates all eight tables and the version number', () async {
      final Database db = await helper.database;
      final List<Map<String, Object?>> rows = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'table' "
        "AND name NOT LIKE 'sqlite_%' AND name NOT LIKE 'android_%' "
        'ORDER BY name',
      );
      expect(rows.map((Map<String, Object?> r) => r['name']), <String>[
        'budget',
        'category',
        'expense',
        'expense_split',
        'person',
        'sync_queue',
        'trip',
        'trip_item',
      ]);
      expect(await db.getVersion(), Migrations.latest);
    });

    test('foreign keys are switched ON', () async {
      final Database db = await helper.database;
      final List<Map<String, Object?>> rows = await db.rawQuery(
        'PRAGMA foreign_keys',
      );
      expect(rows.first.values.first, 1);
    });

    test('creates the indices', () async {
      final Database db = await helper.database;
      final List<Map<String, Object?>> rows = await db.rawQuery(
        "SELECT name FROM sqlite_master WHERE type = 'index' "
        "AND name LIKE 'idx_%'",
      );
      expect(rows, hasLength(5));
    });

    test('seeds 9 categories with keywords, ending with "Other"', () async {
      final List<Category> all = await categories.getAll();
      expect(all, hasLength(9));
      expect(all.first.name, 'Food');
      expect(all.first.keywords, contains('lunch'));
      expect(all.last.name, 'Other');
    });
  });

  group('foreign keys and transactions', () {
    test('unknown category: nothing saved, not even the sync row', () async {
      await expectLater(
        expenses.add(draft(category: 999)),
        throwsA(isA<InvalidDataException>()),
      );
      expect(await expenses.list(), isEmpty);
      expect(await expenses.pendingSyncCount(), 0);
    });

    test('a split for an unknown person rolls back the whole expense',
        () async {
      await expectLater(
        expenses.add(draft(shares: <int, int>{999: 100})),
        throwsA(isA<InvalidDataException>()),
      );
      expect(
        await expenses.list(const ExpenseQuery(includeDeleted: true)),
        isEmpty,
      );
      expect(await expenses.pendingSyncCount(), 0);
    });

    test('CHECK constraint refuses a zero amount even with raw SQL', () async {
      final Database db = await helper.database;
      await expectLater(
        db.rawInsert(
          'INSERT INTO expense (uuid, amount_minor, category_id, date_time, '
          "created_at, updated_at) VALUES ('x', 0, ?, 't', 't', 't')",
          <Object?>[foodId],
        ),
        throwsA(isA<DatabaseException>()),
      );
    });

    test('ON DELETE CASCADE: removing an expense row removes its splits',
        () async {
      final Person aarav = await people.add(name: 'Aarav');
      final Expense e = await expenses.add(
        draft(shares: <int, int>{aarav.id!: 500}),
      );
      final Database db = await helper.database;
      await db.delete('expense', where: 'id = ?', whereArgs: <Object?>[e.id]);

      expect(await SplitDao(db).getForExpense(e.id!), isEmpty);
    });

    test('ON DELETE SET NULL: deleting the payer makes it "paid by me"',
        () async {
      final Person sita = await people.add(name: 'Sita');
      final Expense e = await expenses.add(draft(paidBy: sita.id));
      expect(e.paidByMe, isFalse);

      await people.delete(sita.id!);
      expect((await expenses.getById(e.id!))!.paidByMe, isTrue);
    });
  });

  group('categories', () {
    test('a category in use cannot be deleted', () async {
      await expenses.add(draft());
      await expectLater(
        categories.delete(foodId),
        throwsA(isA<CategoryInUseException>()),
      );
    });

    test('add, update keywords and delete an unused category', () async {
      final Category pets = await categories.add(
        const Category(
          name: ' Pets ',
          color: 0xFF795548,
          icon: 'pets',
          keywords: <String>['Dog Food', 'vet', 'vet'],
        ),
      );
      expect(pets.name, 'Pets');
      expect(pets.keywords, <String>['dog food', 'vet']);

      await categories.update(pets.copyWith(keywords: <String>['cat']));
      expect((await categories.getById(pets.id!))!.keywords, <String>['cat']);

      await categories.delete(pets.id!);
      expect(await categories.getById(pets.id!), isNull);
    });

    test('names are unique, ignoring upper/lower case', () async {
      await expectLater(
        categories.add(
          const Category(name: 'FOOD', color: 0, icon: 'restaurant'),
        ),
        throwsA(isA<InvalidDataException>()),
      );
    });
  });

  group('people', () {
    test('findOrCreate() reuses an existing person (case-insensitive)',
        () async {
      final Person first = await people.findOrCreate('Aarav');
      final Person again = await people.findOrCreate('  aarav ');
      expect(again.id, first.id);
      expect(await people.getAll(), hasLength(1));
    });

    test('a person with splits cannot be deleted', () async {
      final Person aarav = await people.add(name: 'Aarav');
      await expenses.add(draft(shares: <int, int>{aarav.id!: 500}));
      await expectLater(
        people.delete(aarav.id!),
        throwsA(isA<PersonHasSplitsException>()),
      );
    });

    test('empty names are rejected and e-mails are lower-cased', () async {
      await expectLater(
        people.add(name: '   '),
        throwsA(isA<InvalidDataException>()),
      );
      final Person p = await people.add(name: 'Sita', email: 'Sita@Mail.COM');
      expect(p.email, 'sita@mail.com');
    });
  });

  group('budgets', () {
    test('set, read and overwrite the budget of a month', () async {
      expect(await budgets.getForMonth(testNow), isNull);

      await budgets.setForMonth(testNow, const Money(3000000));
      await budgets.setForMonth(testNow, const Money(2500000));

      expect(
        await budgets.getForMonth(DateTime(2026, 11, 1)),
        const Budget(month: '2026-11', amount: Money(2500000)),
      );
      expect(await budgets.getForMonth(DateTime(2026, 12, 1)), isNull);
    });

    test('negative budgets are rejected', () async {
      await expectLater(
        budgets.setForMonth(testNow, const Money(-1)),
        throwsA(isA<InvalidDataException>()),
      );
    });
  });

  group('sync queue', () {
    test('changes are queued oldest-first, can fail and be removed',
        () async {
      final Person aarav = await people.add(name: 'Aarav');
      final Expense e = await expenses.add(draft());
      await expenses.delete(e.id!);
      final SyncQueueDao queue = SyncQueueDao(await helper.database);

      final List<SyncOperation> ops = await queue.pending();
      expect(
        ops.map((SyncOperation o) => '${o.op.name} ${o.entity.name}'),
        <String>['insert person', 'insert expense', 'delete expense'],
      );
      expect(ops[0].entityId, aarav.id);

      await queue.markFailed(ops[1].id!, 'No internet');
      await queue.markFailed(ops[1].id!, 'Timeout');
      final SyncOperation failed = (await queue.pending())[1];
      expect(failed.attempts, 2);
      expect(failed.lastError, 'Timeout');

      await queue.remove(ops[0].id!);
      expect(await queue.count(), 2);
      expect(await queue.pending(limit: 1), hasLength(1));
    });

    test('updating a person is queued too', () async {
      final Person p = await people.add(name: 'Aarav');
      final Person renamed = await people.update(p.copyWith(name: ' Aarav K '));
      expect(renamed.name, 'Aarav K');
      expect((await people.getById(p.id!))!.name, 'Aarav K');
      expect(await SyncQueueDao(await helper.database).count(), 2);
    });
  });

  test('search treats % and _ literally', () async {
    await expenses.add(draft(description: 'tip 50% off'));
    await expenses.add(draft(description: 'tip 500 rupees'));
    final ExpenseDao dao = ExpenseDao(await helper.database);

    final List<Expense> found = await dao.query(
      const ExpenseQuery(search: '50%'),
    );
    expect(found.single.description, 'tip 50% off');
  });

  test('data survives closing and re-opening a database file', () async {
    final Directory dir = await Directory.systemTemp.createTemp('vl_test');
    final String path = '${dir.path}${Platform.pathSeparator}test.db';
    addTearDown(() => dir.delete(recursive: true));

    final DatabaseHelper first = newTestDatabase(path: path);
    final SqliteExpenseRepository repo = SqliteExpenseRepository(first);
    final int food = (await SqliteCategoryRepository(
      first,
    ).getByName('Food'))!.id!;
    await repo.add(
      ExpenseDraft(amount: const Money(100), categoryId: food, dateTime: testNow),
    );
    await first.close();

    final DatabaseHelper second = newTestDatabase(path: path);
    addTearDown(second.close);
    expect(await SqliteExpenseRepository(second).list(), hasLength(1));
    // Re-opening must not seed the categories a second time.
    expect(await SqliteCategoryRepository(second).getAll(), hasLength(9));
  });
}
