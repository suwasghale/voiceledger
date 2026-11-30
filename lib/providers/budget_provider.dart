import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../data/repositories/budget_repository.dart';
import '../models/budget.dart';
import '../models/money.dart';
import '../utils/budget_calculator.dart';
import '../utils/clock.dart';

/// This month's budget and the "Safe to spend today" result.
///
/// It needs the spending totals from `ExpenseProvider`. Instead of the two
/// providers calling each other, `app.dart` uses a
/// `ChangeNotifierProxyProvider`: whenever ExpenseProvider changes,
/// Provider calls [updateSpending] here with the new totals.
class BudgetProvider extends ChangeNotifier {
  /// Creates the provider; call [load] to read the budget.
  BudgetProvider(this._repository, {this._clock = systemClock});

  final BudgetRepository _repository;
  final Clock _clock;

  Budget? _budget;
  Money _spentThisMonth = const Money.zero();
  Money _spentToday = const Money.zero();

  /// This month's budget, or null when the user has not set one.
  Budget? get budget => _budget;

  /// True when a budget exists for this month.
  bool get hasBudget => _budget != null;

  /// The calculation for the dashboard ring, or null without a budget.
  SafeToSpend? get safeToSpend {
    final Budget? b = _budget;
    if (b == null) return null;
    return BudgetCalculator.safeToSpend(
      budget: b.amount,
      spentThisMonth: _spentThisMonth,
      spentToday: _spentToday,
      now: _clock(),
    );
  }

  /// Reads this month's budget.
  Future<void> load() async {
    _budget = await _repository.getForMonth(_clock());
    notifyListeners();
  }

  /// Saves a new budget for this month.
  Future<void> setBudget(Money amount) async {
    _budget = await _repository.setForMonth(_clock(), amount);
    notifyListeners();
  }

  /// Receives new totals from ExpenseProvider (via the proxy provider).
  void updateSpending({required Money month, required Money today}) {
    if (month == _spentThisMonth && today == _spentToday) return;
    _spentThisMonth = month;
    _spentToday = today;
    notifyListeners();
  }
}
