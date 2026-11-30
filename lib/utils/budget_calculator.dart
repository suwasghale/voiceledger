import 'package:meta/meta.dart';

import '../models/money.dart';
import 'date_utils.dart';

/// The result of the "Safe to spend today" calculation.
@immutable
class SafeToSpend {
  /// Creates a result (normally built by [BudgetCalculator.safeToSpend]).
  const SafeToSpend({
    required this.budget,
    required this.spentThisMonth,
    required this.spentToday,
    required this.daysLeft,
    required this.dailyAllowance,
    required this.safeToday,
  });

  /// The monthly budget.
  final Money budget;

  /// Spent in this month so far (today included).
  final Money spentThisMonth;

  /// Spent today.
  final Money spentToday;

  /// Days left in the month, **today included** (1 on the last day).
  final int daysLeft;

  /// What you may spend per day for the rest of the month, as of the
  /// start of today: (budget − spent before today) ÷ days left.
  final Money dailyAllowance;

  /// What you may still spend *today*: allowance − spent today.
  /// Negative when you spent more than today's allowance.
  final Money safeToday;

  /// Budget left for the month (negative when over budget).
  Money get remainingBudget => budget - spentThisMonth;

  /// True when the whole month's budget is used up.
  bool get isOverBudget => spentThisMonth > budget;

  /// True when today's spending went past today's allowance.
  bool get isOverToday => safeToday.isNegative;

  /// How much of today's allowance is used, from 0.0 to 1.0 (for the ring).
  double get todayProgress {
    if (dailyAllowance.minor <= 0) return spentToday.isZero ? 0 : 1;
    return (spentToday.minor / dailyAllowance.minor).clamp(0.0, 1.0);
  }
}

/// Pure functions for budget maths (no database, no Flutter).
abstract final class BudgetCalculator {
  /// Calculates "Safe to spend today".
  ///
  /// The brief's formula is *(monthly budget − spent this month) ÷ days
  /// left*. Used literally, spending Rs 300 today would only lower today's
  /// number by 300 ÷ days-left, which feels wrong to a user. So we split
  /// it in two steps:
  /// 1. **daily allowance** = (budget − spent *before* today) ÷ days left
  ///    (today included) – this is the brief's formula at the start of
  ///    the day, and it does not move during the day;
  /// 2. **safe today** = daily allowance − spent today – drops rupee for
  ///    rupee as you spend.
  ///
  /// The allowance is rounded **down** to the paisa, so we never tell the
  /// user they can spend more than they really can. When the budget is
  /// already used up the allowance is zero, never negative.
  static SafeToSpend safeToSpend({
    required Money budget,
    required Money spentThisMonth,
    required Money spentToday,
    required DateTime now,
  }) {
    final int daysLeft = CalendarUtils.daysInMonth(now) - now.day + 1;
    final Money spentBeforeToday = spentThisMonth - spentToday;
    final int leftAtStartOfDay = (budget - spentBeforeToday).minor;
    final Money allowance = Money(
      leftAtStartOfDay <= 0 ? 0 : leftAtStartOfDay ~/ daysLeft,
      currency: budget.currency,
    );
    return SafeToSpend(
      budget: budget,
      spentThisMonth: spentThisMonth,
      spentToday: spentToday,
      daysLeft: daysLeft,
      dailyAllowance: allowance,
      safeToday: allowance - spentToday,
    );
  }
}
