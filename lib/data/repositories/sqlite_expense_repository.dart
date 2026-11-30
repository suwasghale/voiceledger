import 'package:sqflite/sqflite.dart';

import '../../models/expense.dart';
import '../../models/expense_draft.dart';
import '../../models/expense_split.dart';
import '../../models/money.dart';
import '../../models/sync_operation.dart';
import '../../utils/clock.dart';
import '../../utils/id_generator.dart';
import '../daos/expense_dao.dart';
import '../daos/split_dao.dart';
import '../daos/sync_queue_dao.dart';
import '../data_exceptions.dart';
import '../database_helper.dart';
import '../expense_query.dart';
import 'expense_repository.dart';

/// [ExpenseRepository] stored in SQLite.
///
/// Every write runs inside `db.transaction(...)`: the expense row, its
/// split rows and the sync-queue row are saved **together or not at all**.
/// If anything fails half-way (for example a split points to a person who
/// does not exist), SQLite rolls everything back.
class SqliteExpenseRepository implements ExpenseRepository {
  /// Creates the repository.
  SqliteExpenseRepository(
    this._helper, {
    IdGenerator? ids,
    this._clock = systemClock, // callers pass `clock:`
    this.currency = Money.defaultCurrency,
  }) : _ids = ids ?? IdGenerator();

  final DatabaseHelper _helper;
  final IdGenerator _ids;
  final Clock _clock;

  /// Currency used for totals.
  final String currency;

  @override
  Future<Expense> add(ExpenseDraft draft) async {
    _validate(draft.amount, draft.shares);
    final DateTime now = _clock();
    final Expense expense = Expense(
      uuid: _ids.uuidV4(),
      amount: draft.amount,
      description: draft.description.trim(),
      categoryId: draft.categoryId,
      paidByPersonId: draft.paidByPersonId,
      paymentMethod: draft.paymentMethod,
      dateTime: draft.dateTime,
      lat: draft.lat,
      lng: draft.lng,
      photoPath: draft.photoPath,
      isRecurring: draft.isRecurring,
      createdAt: now,
      updatedAt: now,
    );

    final Database db = await _helper.database;
    return _guard(
      () => db.transaction((Transaction txn) async {
        final int id = await ExpenseDao(txn).insert(expense);
        await SplitDao(txn).replaceForExpense(id, _toSplits(id, draft.shares));
        await _enqueue(txn, id, SyncOp.insert, now);
        return expense.copyWith(id: id);
      }),
    );
  }

  @override
  Future<Expense> update(Expense expense, {Map<int, int>? shares}) async {
    final int id = _requireId(expense);
    _validate(expense.amount, shares ?? const <int, int>{});
    final DateTime now = _clock();
    final Expense changed = expense.copyWith(updatedAt: now);

    final Database db = await _helper.database;
    return _guard(
      () => db.transaction((Transaction txn) async {
        final int rows = await ExpenseDao(txn).update(changed);
        if (rows == 0) throw NotFoundException('Expense $id');
        if (shares != null) {
          final SplitDao splits = SplitDao(txn);
          // Keep "settled" for people whose share did not change.
          final Map<int, ExpenseSplit> old = <int, ExpenseSplit>{
            for (final ExpenseSplit s in await splits.getForExpense(id))
              s.personId: s,
          };
          final List<ExpenseSplit> updated = <ExpenseSplit>[
            for (final MapEntry<int, int> e in shares.entries)
              ExpenseSplit(
                expenseId: id,
                personId: e.key,
                shareMinor: e.value,
                settled:
                    old[e.key]?.shareMinor == e.value &&
                    (old[e.key]?.settled ?? false),
              ),
          ];
          await splits.replaceForExpense(id, updated);
        } else {
          // Shares unchanged: the new amount must still cover them.
          final List<ExpenseSplit> current = await SplitDao(
            txn,
          ).getForExpense(id);
          _validate(changed.amount, <int, int>{
            for (final ExpenseSplit s in current) s.personId: s.shareMinor,
          });
        }
        await _enqueue(txn, id, SyncOp.update, now);
        return changed;
      }),
    );
  }

  @override
  Future<void> delete(int id) => _setDeleted(id, deleted: true);

  @override
  Future<void> restore(int id) => _setDeleted(id, deleted: false);

  Future<void> _setDeleted(int id, {required bool deleted}) async {
    final DateTime now = _clock();
    final Database db = await _helper.database;
    await db.transaction((Transaction txn) async {
      final int rows = await ExpenseDao(
        txn,
      ).setDeleted(id, deleted: deleted, updatedAt: now);
      if (rows == 0) throw NotFoundException('Expense $id');
      await _enqueue(txn, id, deleted ? SyncOp.delete : SyncOp.update, now);
    });
  }

  @override
  Future<Expense?> getById(int id) async =>
      ExpenseDao(await _helper.database).getById(id);

  @override
  Future<List<Expense>> list([
    ExpenseQuery query = const ExpenseQuery(),
  ]) async => ExpenseDao(await _helper.database).query(query);

  @override
  Future<List<ExpenseSplit>> splitsFor(int expenseId) async =>
      SplitDao(await _helper.database).getForExpense(expenseId);

  @override
  Future<List<ExpenseSplit>> splitsForPerson(int personId) async =>
      SplitDao(await _helper.database).getForPerson(personId);

  @override
  Future<void> setSettled({
    required int expenseId,
    required int personId,
    required bool settled,
  }) async {
    final DateTime now = _clock();
    final Database db = await _helper.database;
    await db.transaction((Transaction txn) async {
      final int rows = await SplitDao(txn).setSettled(
        expenseId: expenseId,
        personId: personId,
        settled: settled,
      );
      if (rows == 0) {
        throw NotFoundException('Split of expense $expenseId / $personId');
      }
      await _enqueue(txn, expenseId, SyncOp.update, now);
    });
  }

  @override
  Future<Money> totalSpent({
    required DateTime from,
    required DateTime to,
    String? currency,
  }) async {
    final String c = currency ?? this.currency;
    final int minor = await ExpenseDao(
      await _helper.database,
    ).sumMinor(from: from, to: to, currency: c);
    return Money(minor, currency: c);
  }

  @override
  Future<Map<int, Money>> totalsByCategory({
    required DateTime from,
    required DateTime to,
    String? currency,
  }) async {
    final String c = currency ?? this.currency;
    final Map<int, int> totals = await ExpenseDao(
      await _helper.database,
    ).totalsByCategory(from: from, to: to, currency: c);
    return totals.map(
      (int id, int minor) => MapEntry(id, Money(minor, currency: c)),
    );
  }

  @override
  Future<int> pendingSyncCount() async =>
      SyncQueueDao(await _helper.database).count();

  // ----------------------------------------------------------- helpers ---

  /// Business rules checked *before* touching the database.
  void _validate(Money amount, Map<int, int> shares) {
    if (amount.minor <= 0) {
      throw const InvalidDataException('Amount must be more than zero');
    }
    if (shares.values.any((int share) => share < 0)) {
      throw const InvalidDataException('A share cannot be negative');
    }
    final int sharedTotal = shares.values.fold(0, (int a, int b) => a + b);
    if (sharedTotal > amount.minor) {
      throw const InvalidDataException(
        'The shares add up to more than the expense',
      );
    }
  }

  List<ExpenseSplit> _toSplits(int expenseId, Map<int, int> shares) =>
      <ExpenseSplit>[
        for (final MapEntry<int, int> e in shares.entries)
          ExpenseSplit(expenseId: expenseId, personId: e.key, shareMinor: e.value),
      ];

  Future<void> _enqueue(
    DatabaseExecutor txn,
    int expenseId,
    SyncOp op,
    DateTime now,
  ) => SyncQueueDao(txn).enqueue(
    SyncOperation(
      entity: SyncEntity.expense,
      entityId: expenseId,
      op: op,
      createdAt: now,
    ),
  );

  int _requireId(Expense expense) {
    final int? id = expense.id;
    if (id == null) {
      throw const InvalidDataException('Expense has not been saved yet');
    }
    return id;
  }

  /// Turns SQLite errors into the app's own [DataException]s.
  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DatabaseException catch (e) {
      if (e.toString().contains('FOREIGN KEY constraint failed')) {
        throw const InvalidDataException(
          'Unknown category or person for this expense',
        );
      }
      rethrow;
    }
  }
}
