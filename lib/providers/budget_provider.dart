import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../data/repositories/budget_repository.dart';
import '../models/budget.dart';
import '../models/money.dart';
import '../utils/budget_calculator.dart';
import '../utils/clock.dart';

/// This month's budget and the "Safe to spend today" result.
///
/// It needs data from two other providers. Instead of providers calling
/// each other, `app.dart` uses a `ChangeNotifierProxyProvider2`: whenever
/// SettingsProvider or ExpenseProvider change, Provider passes the new
/// values in through [updateSettings] and [updateSpending].
class BudgetProvider extends ChangeNotifier {
  /// Creates the provider; call [load] to read the budget.
  BudgetProvider(this._repository, {this._clock = systemClock});

  final BudgetRepository _repository;
  final Clock _clock;

  Budget? _monthBudget;
  Money? _defaultBudget;
  String _currency = Money.defaultCurrency;
  Money _spentThisMonth = const Money.zero();
  Money _spentToday = const Money.zero();

  /// The budget in use this month: this month's own budget if set,
  /// otherwise the default budget from Settings, otherwise null.
  Money? get budget {
    final Budget? own = _monthBudget;
    if (own != null) return Money(own.amount.minor, currency: _currency);
    return _defaultBudget;
  }

  /// True when the budget comes from Settings (no budget for this month).
  bool get usesDefault => _monthBudget == null && _defaultBudget != null;

  /// True when there is any budget.
  bool get hasBudget => budget != null;

  /// The calculation for the dashboard ring, or null without a budget.
  SafeToSpend? get safeToSpend {
    final Money? b = budget;
    if (b == null) return null;
    // Just after the currency changes, the totals may still be in the old
    // currency for one frame (they reload in the background). Count them
    // as zero instead of mixing currencies.
    Money inBudgetCurrency(Money m) =>
        m.currency == b.currency ? m : Money.zero(currency: b.currency);
    return BudgetCalculator.safeToSpend(
      budget: b,
      spentThisMonth: inBudgetCurrency(_spentThisMonth),
      spentToday: inBudgetCurrency(_spentToday),
      now: _clock(),
    );
  }

  /// Reads this month's budget.
  Future<void> load() async {
    _monthBudget = await _repository.getForMonth(_clock());
    notifyListeners();
  }

  /// Saves a budget for *this month only*.
  Future<void> setBudget(Money amount) async {
    _monthBudget = await _repository.setForMonth(_clock(), amount);
    notifyListeners();
  }

  /// Receives the currency and default budget from SettingsProvider.
  void updateSettings({required String currency, Money? defaultBudget}) {
    if (currency == _currency && defaultBudget == _defaultBudget) return;
    _currency = currency;
    _defaultBudget = defaultBudget;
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
