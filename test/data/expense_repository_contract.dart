import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/data/data_exceptions.dart';
import 'package:voiceledger/data/expense_query.dart';
import 'package:voiceledger/data/repositories/expense_repository.dart';
import 'package:voiceledger/models/expense.dart';
import 'package:voiceledger/models/expense_draft.dart';
import 'package:voiceledger/models/expense_split.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/models/payment_method.dart';

/// What a contract test needs from each implementation.
abstract class ExpenseRepoHarness {
  /// The repository under test (valid after [setUp]).
  ExpenseRepository get repo;

  /// Id of a category that exists ("Food").
  int get foodId;

  /// Id of another category that exists ("Transport").
  int get transportId;

  /// Moves the fake clock to [time].
  set now(DateTime time);

  /// Prepares a fresh, empty repository.
  Future<void> setUp();

  /// Creates a person and returns their id.
  Future<int> newPerson(String name);

  /// Cleans up.
  Future<void> tearDown();
}

/// The *contract*: behaviour every [ExpenseRepository] must have.
///
/// The same tests run against SQLite and against the in-memory fake.
void expenseRepositoryContract(
  String name,
  ExpenseRepoHarness Function() createHarness,
) {
  group('$name – ExpenseRepository contract', () {
    late ExpenseRepoHarness h;
    final DateTime day = DateTime(2026, 11, 30, 12);

    ExpenseDraft draft({
      int amount = 85000,
      int? category,
      DateTime? at,
      String description = 'lunch',
      Map<int, int> shares = const <int, int>{},
    }) => ExpenseDraft(
      amount: Money(amount),
      categoryId: category ?? h.foodId,
      dateTime: at ?? day,
      description: description,
      shares: shares,
    );

    setUp(() async {
      h = createHarness();
      await h.setUp();
      h.now = DateTime(2026, 11, 30, 10);
    });
    tearDown(() => h.tearDown());

    test('add() assigns id, uuid and timestamps, and getById finds it',
        () async {
      final Expense saved = await h.repo.add(
        draft(description: '  lunch and coffee  '),
      );

      expect(saved.id, isNotNull);
      expect(saved.uuid, isNotEmpty);
      expect(saved.description, 'lunch and coffee'); // trimmed
      expect(saved.createdAt, DateTime(2026, 11, 30, 10));
      expect(saved.paymentMethod, PaymentMethod.cash);
      expect(await h.repo.getById(saved.id!), saved);
    });

    test('add() rejects zero amount and saves nothing', () async {
      await expectLater(
        h.repo.add(draft(amount: 0)),
        throwsA(isA<InvalidDataException>()),
      );
      expect(await h.repo.list(), isEmpty);
    });

    test('add() rejects shares bigger than the amount', () async {
      final int aarav = await h.newPerson('Aarav');
      await expectLater(
        h.repo.add(draft(amount: 1000, shares: <int, int>{aarav: 1001})),
        throwsA(isA<InvalidDataException>()),
      );
      await expectLater(
        h.repo.add(draft(shares: <int, int>{aarav: -1})),
        throwsA(isA<InvalidDataException>()),
      );
      expect(await h.repo.list(), isEmpty);
    });

    test('add() stores splits (many-to-many)', () async {
      final int aarav = await h.newPerson('Aarav');
      final int sita = await h.newPerson('Sita');
      final Expense e = await h.repo.add(
        draft(amount: 90000, shares: <int, int>{aarav: 30000, sita: 30000}),
      );

      final List<ExpenseSplit> splits = await h.repo.splitsFor(e.id!);
      expect(splits.map((ExpenseSplit s) => s.personId), <int>[aarav, sita]);
      expect(splits.every((ExpenseSplit s) => s.shareMinor == 30000), isTrue);
      expect(splits.every((ExpenseSplit s) => !s.settled), isTrue);
    });

    test('list() returns newest first and applies every filter', () async {
      final Expense older = await h.repo.add(
        draft(at: DateTime(2026, 11, 29, 9), description: 'Taxi home',
            category: h.transportId),
      );
      final Expense newer = await h.repo.add(
        draft(at: DateTime(2026, 11, 30, 20), description: 'Dinner'),
      );
      await h.repo.add(draft(at: DateTime(2026, 10, 15), description: 'Old'));

      expect(
        (await h.repo.list()).map((Expense e) => e.id).take(2),
        <int?>[newer.id, older.id],
      );
      // Date range: from inclusive, to exclusive.
      final List<Expense> november = await h.repo.list(
        ExpenseQuery(from: DateTime(2026, 11), to: DateTime(2026, 12)),
      );
      expect(november, hasLength(2));
      final List<Expense> onlyThe29th = await h.repo.list(
        ExpenseQuery(from: DateTime(2026, 11, 29), to: DateTime(2026, 11, 30)),
      );
      expect(onlyThe29th.single.id, older.id);
      // Category and case-insensitive search.
      expect(
        (await h.repo.list(ExpenseQuery(categoryId: h.transportId))).single.id,
        older.id,
      );
      expect(
        (await h.repo.list(const ExpenseQuery(search: 'TAXI'))).single.id,
        older.id,
      );
      expect(await h.repo.list(const ExpenseQuery(limit: 1)), hasLength(1));
    });

    test('delete() hides the expense and restore() brings it back (Undo)',
        () async {
      final Expense e = await h.repo.add(draft());
      await h.repo.delete(e.id!);

      expect(await h.repo.list(), isEmpty);
      expect(
        await h.repo.list(const ExpenseQuery(includeDeleted: true)),
        hasLength(1),
      );
      expect((await h.repo.getById(e.id!))!.deleted, isTrue);

      await h.repo.restore(e.id!);
      expect((await h.repo.list()).single.id, e.id);
    });

    test('update() saves changes and a new updatedAt', () async {
      final Expense e = await h.repo.add(draft());
      h.now = DateTime(2026, 11, 30, 11);

      final Expense changed = await h.repo.update(
        e.copyWith(amount: const Money(90000), description: 'brunch'),
      );

      expect(changed.updatedAt, DateTime(2026, 11, 30, 11));
      final Expense reloaded = (await h.repo.getById(e.id!))!;
      expect(reloaded.amount, const Money(90000));
      expect(reloaded.description, 'brunch');
      expect(reloaded.createdAt, e.createdAt);
    });

    test('update() replaces shares but keeps "settled" for unchanged ones',
        () async {
      final int aarav = await h.newPerson('Aarav');
      final int sita = await h.newPerson('Sita');
      final Expense e = await h.repo.add(
        draft(amount: 90000, shares: <int, int>{aarav: 30000, sita: 30000}),
      );
      await h.repo.setSettled(expenseId: e.id!, personId: aarav, settled: true);

      await h.repo.update(e, shares: <int, int>{aarav: 30000, sita: 45000});

      final List<ExpenseSplit> splits = await h.repo.splitsFor(e.id!);
      expect(splits[0].settled, isTrue); // Aarav: same share → still settled
      expect(splits[1].shareMinor, 45000); // Sita: new share
    });

    test('update() refuses an amount smaller than the existing shares',
        () async {
      final int aarav = await h.newPerson('Aarav');
      final Expense e = await h.repo.add(
        draft(amount: 10000, shares: <int, int>{aarav: 5000}),
      );
      await expectLater(
        h.repo.update(e.copyWith(amount: const Money(4000))),
        throwsA(isA<InvalidDataException>()),
      );
    });

    test('unknown ids throw NotFoundException', () async {
      final Expense e = await h.repo.add(draft());
      await expectLater(
        h.repo.update(e.copyWith(id: 9999)),
        throwsA(isA<NotFoundException>()),
      );
      await expectLater(h.repo.delete(9999), throwsA(isA<NotFoundException>()));
      expect(await h.repo.getById(9999), isNull);
    });

    test('totals ignore deleted expenses and respect the date range',
        () async {
      await h.repo.add(draft(amount: 85000));
      await h.repo.add(draft(amount: 30000, category: h.transportId));
      final Expense gone = await h.repo.add(draft(amount: 99999));
      await h.repo.add(draft(amount: 50000, at: DateTime(2026, 10, 1)));
      await h.repo.delete(gone.id!);

      final DateTime from = DateTime(2026, 11);
      final DateTime to = DateTime(2026, 12);
      expect(await h.repo.totalSpent(from: from, to: to), const Money(115000));
      expect(await h.repo.totalsByCategory(from: from, to: to), <int, Money>{
        h.foodId: const Money(85000),
        h.transportId: const Money(30000),
      });
    });

    test('splitsForPerson() skips deleted expenses', () async {
      final int aarav = await h.newPerson('Aarav');
      final Expense kept = await h.repo.add(
        draft(shares: <int, int>{aarav: 100}),
      );
      final Expense gone = await h.repo.add(
        draft(shares: <int, int>{aarav: 200}),
      );
      await h.repo.delete(gone.id!);

      final List<ExpenseSplit> splits = await h.repo.splitsForPerson(aarav);
      expect(splits.single.expenseId, kept.id);
    });

    test('every change is queued for sync', () async {
      final int before = await h.repo.pendingSyncCount();
      final Expense e = await h.repo.add(draft());
      await h.repo.update(e.copyWith(description: 'x'));
      await h.repo.delete(e.id!);
      expect(await h.repo.pendingSyncCount(), before + 3);
    });
  });
}
