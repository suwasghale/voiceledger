import 'database_helper.dart';
import 'repositories/budget_repository.dart';
import 'repositories/category_repository.dart';
import 'repositories/expense_repository.dart';
import 'repositories/person_repository.dart';
import 'repositories/sqlite_budget_repository.dart';
import 'repositories/sqlite_category_repository.dart';
import 'repositories/sqlite_expense_repository.dart';
import 'repositories/sqlite_person_repository.dart';
import 'repositories/sqlite_sync_repository.dart';
import 'repositories/sync_repository.dart';

/// All repositories the app needs, created in one place.
///
/// `main()` builds the real SQLite ones with [AppRepositories.sqlite];
/// widget tests build in-memory fakes and pass them to the app instead.
/// This is called a *composition root*: the only place that decides which
/// implementation is used.
class AppRepositories {
  /// Groups existing repositories (tests use this with fakes).
  const AppRepositories({
    required this.expenses,
    required this.categories,
    required this.people,
    required this.budgets,
    required this.sync,
    this.database,
  });

  /// The real repositories, all sharing one SQLite database.
  factory AppRepositories.sqlite(DatabaseHelper db) => AppRepositories(
    database: db,
    expenses: SqliteExpenseRepository(db),
    categories: SqliteCategoryRepository(db),
    people: SqlitePersonRepository(db),
    budgets: SqliteBudgetRepository(db),
    sync: SqliteSyncRepository(db),
  );

  /// Expenses and splits.
  final ExpenseRepository expenses;

  /// Local ledger for transactions spanning multiple tables.
  final DatabaseHelper? database;

  /// Categories and their keywords.
  final CategoryRepository categories;

  /// People you share costs with.
  final PersonRepository people;

  /// Monthly budgets.
  final BudgetRepository budgets;

  /// The sync queue and merging of server data (used by `SyncService`).
  final SyncRepository sync;
}
