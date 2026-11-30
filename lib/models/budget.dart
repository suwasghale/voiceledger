import 'package:meta/meta.dart';

import '../utils/date_utils.dart';
import 'money.dart';

/// The spending budget for one calendar month (table `budget`).
@immutable
class Budget {
  /// Creates a budget for [month] (format `YYYY-MM`).
  const Budget({required this.month, required this.amount});

  /// Creates a budget for the month that contains [date].
  factory Budget.forDate(DateTime date, Money amount) =>
      Budget(month: CalendarUtils.monthKey(date), amount: amount);

  /// Rebuilds a budget from a database row. The budget table has no
  /// currency column: budgets use the app currency, passed in [currency].
  factory Budget.fromMap(
    Map<String, Object?> map, {
    String currency = Money.defaultCurrency,
  }) {
    return Budget(
      month: map['month'] as String,
      amount: Money(map['amount_minor'] as int, currency: currency),
    );
  }

  /// Month key, e.g. `2026-11` (primary key of the table).
  final String month;

  /// The amount you plan to spend in that month.
  final Money amount;

  /// Converts to a database row.
  Map<String, Object?> toMap() => <String, Object?>{
    'month': month,
    'amount_minor': amount.minor,
  };

  @override
  bool operator ==(Object other) =>
      other is Budget && other.month == month && other.amount == amount;

  @override
  int get hashCode => Object.hash(month, amount);

  @override
  String toString() => 'Budget($month, $amount)';
}
