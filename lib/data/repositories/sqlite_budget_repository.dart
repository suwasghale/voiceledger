import '../../models/budget.dart';
import '../../models/money.dart';
import '../../utils/date_utils.dart';
import '../daos/budget_dao.dart';
import '../data_exceptions.dart';
import '../database_helper.dart';
import 'budget_repository.dart';

/// [BudgetRepository] stored in SQLite (budgets are not synced).
class SqliteBudgetRepository implements BudgetRepository {
  /// Creates the repository; [currency] is the app currency.
  SqliteBudgetRepository(this._helper, {this.currency = Money.defaultCurrency});

  final DatabaseHelper _helper;

  /// Currency of all budgets.
  final String currency;

  @override
  Future<Budget?> getForMonth(DateTime date) async => BudgetDao(
    await _helper.database,
  ).get(CalendarUtils.monthKey(date), currency: currency);

  @override
  Future<Budget> setForMonth(DateTime date, Money amount) async {
    if (amount.isNegative) {
      throw const InvalidDataException('Budget cannot be negative');
    }
    final Budget budget = Budget.forDate(date, amount);
    await BudgetDao(await _helper.database).upsert(budget);
    return budget;
  }
}
