import '../../models/budget.dart';
import '../../models/money.dart';

/// Monthly budgets.
abstract interface class BudgetRepository {
  /// The budget for the month that contains [date], or null if not set.
  Future<Budget?> getForMonth(DateTime date);

  /// Sets (or replaces) the budget for the month that contains [date].
  Future<Budget> setForMonth(DateTime date, Money amount);
}
