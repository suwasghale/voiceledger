import 'database_helper.dart';
import 'repositories/budget_repository.dart';
import 'repositories/category_repository.dart';
import 'repositories/expense_repository.dart';
import 'repositories/person_repository.dart';
import 'repositories/sqlite_budget_repository.dart';
import 'repositories/sqlite_category_repository.dart';
import 'repositories/sqlite_expense_repository.dart';
import 'repositories/sqlite_person_repository.dart';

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
  });

  /// The real repositories, all sharing one SQLite database.
  factory AppRepositories.sqlite(DatabaseHelper db) => AppRepositories(
    expenses: SqliteExpenseRepository(db),
    categories: SqliteCategoryRepository(db),
    people: SqlitePersonRepository(db),
    budgets: SqliteBudgetRepository(db),
  );

  /// Expenses and splits.
  final ExpenseRepository expenses;

  /// Categories and their keywords.
  final CategoryRepository categories;

  /// People you share costs with.
  final PersonRepository people;

  /// Monthly budgets.
  final BudgetRepository budgets;
}
