import '../../models/expense.dart';
import '../../models/expense_draft.dart';
import '../../models/expense_split.dart';
import '../../models/money.dart';
import '../expense_query.dart';

/// Everything the app can do with expenses – *what*, not *how*.
///
/// This is an **abstract interface**: providers and screens depend on it,
/// not on SQLite. The app uses `SqliteExpenseRepository`; tests can use an
/// in-memory fake with exactly the same behaviour. Swapping the storage
/// never requires changing the UI (the "D" of SOLID: dependency inversion).
abstract interface class ExpenseRepository {
  /// Saves a new expense and its splits; returns it with its id and UUID.
  ///
  /// Throws `InvalidDataException` when the amount is not positive, the
  /// shares add up to more than the amount, or a category/person id does
  /// not exist. Nothing is saved when it throws.
  Future<Expense> add(ExpenseDraft draft);

  /// Saves changes to an existing expense. When [shares] is given, the
  /// splits are replaced (person id → share in minor units).
  Future<Expense> update(Expense expense, {Map<int, int>? shares});

  /// Soft-deletes an expense (it disappears from lists, Undo is possible).
  Future<void> delete(int id);

  /// Undoes [delete].
  Future<void> restore(int id);

  /// One expense (deleted ones included), or null.
  Future<Expense?> getById(int id);

  /// Expenses matching [query], newest first.
  Future<List<Expense>> list([ExpenseQuery query = const ExpenseQuery()]);

  /// The splits of one expense.
  Future<List<ExpenseSplit>> splitsFor(int expenseId);

  /// The splits that one person owes, for expenses that are not deleted.
  Future<List<ExpenseSplit>> splitsForPerson(int personId);

  /// Marks one person's share of an expense as paid back (or not).
  Future<void> setSettled({
    required int expenseId,
    required int personId,
    required bool settled,
  });

  /// Total spent between [from] (inclusive) and [to] (exclusive), counting
  /// only expenses in [currency] (default: the repository's currency).
  Future<Money> totalSpent({
    required DateTime from,
    required DateTime to,
    String? currency,
  });

  /// Total per category id between [from] and [to], in [currency] only.
  Future<Map<int, Money>> totalsByCategory({
    required DateTime from,
    required DateTime to,
    String? currency,
  });

  /// Number of local changes not yet sent to the server.
  Future<int> pendingSyncCount();
}
