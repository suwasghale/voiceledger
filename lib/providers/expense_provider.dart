import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../data/expense_query.dart';
import '../data/repositories/expense_repository.dart';
import '../data/repositories/person_repository.dart';
import '../models/expense.dart';
import '../models/expense_draft.dart';
import '../models/expense_split.dart';
import '../models/money.dart';
import '../models/parsed_expense.dart';
import '../models/person.dart';
import '../services/location_service.dart';
import '../utils/clock.dart';
import '../utils/date_utils.dart';
import '../utils/split_calculator.dart';

/// Today's expenses and the spending totals, for the dashboard.
///
/// Screens never talk to the database directly: they call methods here,
/// this class calls the repository, updates its fields and calls
/// [notifyListeners] so every widget that shows the data rebuilds.
class ExpenseProvider extends ChangeNotifier {
  /// Creates the provider; call [load] to read today's data.
  ///
  /// Private named parameters: callers write `expenses:`, `people:` and
  /// `clock:`; the values go straight into the private fields.
  ExpenseProvider({
    required this._expenses,
    required this._people,
    this._clock = systemClock,
    this._currency = Money.defaultCurrency,
  });

  final ExpenseRepository _expenses;
  final PersonRepository _people;
  final Clock _clock;
  String _currency;

  /// Currency of new expenses and totals (from Settings).
  String get currency => _currency;

  /// Called by the proxy provider when the currency setting changes.
  ///
  /// The reload is started in a *microtask* (right after the current
  /// build) because providers must not notify listeners in the middle of
  /// building the widget tree.
  void updateCurrency(String currency) {
    if (currency == _currency) return;
    _currency = currency;
    Future<void>.microtask(load);
  }

  /// The clock this provider uses for "today", shared with the parser so
  /// everything agrees on what "now" is.
  Clock get clock => _clock;

  List<Expense> _today = <Expense>[];
  Money _todaySpent = const Money.zero();
  Money _monthSpent = const Money.zero();
  bool _isLoading = false;
  Object? _error;
  int _revision = 0;

  /// Today's expenses, newest first (read-only view).
  List<Expense> get today => List<Expense>.unmodifiable(_today);

  /// Total spent today.
  Money get todaySpent => _todaySpent;

  /// Total spent this month (today included).
  Money get monthSpent => _monthSpent;

  /// True while data is being read for the first time.
  bool get isLoading => _isLoading;

  /// The last error, or null. Shown by the dashboard with a Retry button.
  Object? get error => _error;

  /// Goes up by one after every change, so other screens (History,
  /// Categories…) know they should reload.
  int get revision => _revision;

  /// Reads today's expenses and this month's totals.
  Future<void> load() async {
    _isLoading = _today.isEmpty;
    _error = null;
    notifyListeners();
    try {
      final DateTime now = _clock();
      _today = await _expenses.list(
        ExpenseQuery(
          from: CalendarUtils.startOfDay(now),
          to: CalendarUtils.endOfDay(now),
        ),
      );
      await _loadTotals(now);
    } on Object catch (e) {
      _error = e;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> _loadTotals(DateTime now) async {
    _todaySpent = await _expenses.totalSpent(
      from: CalendarUtils.startOfDay(now),
      to: CalendarUtils.endOfDay(now),
      currency: _currency,
    );
    _monthSpent = await _expenses.totalSpent(
      from: CalendarUtils.startOfMonth(now),
      to: CalendarUtils.endOfMonth(now),
      currency: _currency,
    );
  }

  /// Reloads after the sync service changed the database behind our back
  /// (new revision → History, People and details reload too).
  Future<void> reloadAfterSync() async {
    _revision++;
    await load();
  }

  /// Saves one expense from the manual form.
  Future<Expense> addDraft(ExpenseDraft draft) async {
    final Expense saved = await _expenses.add(draft);
    _revision++;
    await load();
    return saved;
  }

  /// Saves changes made in the edit form.
  Future<Expense> update(Expense expense) async {
    final Expense saved = await _expenses.update(expense);
    _revision++;
    await load();
    return saved;
  }

  /// Saves expenses understood by the parser (typed or spoken).
  ///
  /// Names like "Aarav" are turned into people (created if new), and an
  /// equal split is calculated for each expense.
  ///
  /// [at] is where the user was when saving (null = not recorded).
  Future<List<Expense>> addParsed(
    List<ParsedExpense> items, {
    GeoPoint? at,
  }) async {
    final List<Expense> saved = <Expense>[];
    for (final ParsedExpense item in items) {
      final List<int> splitIds = <int>[
        for (final String name in item.splitWith)
          (await _people.findOrCreate(name)).id!,
      ];
      final Person? payer = item.paidBy == null
          ? null
          : await _people.findOrCreate(item.paidBy!);
      final Money amount = Money(item.amount.minor, currency: _currency);

      saved.add(
        await _expenses.add(
          ExpenseDraft(
            amount: amount,
            categoryId: item.category.id!,
            dateTime: item.date,
            description: item.description,
            paidByPersonId: payer?.id,
            isRecurring: item.isRecurring,
            lat: at?.lat,
            lng: at?.lng,
            shares: SplitCalculator.equalShares(
              amount: amount,
              personIds: splitIds,
              paidByPersonId: payer?.id,
            ),
          ),
        ),
      );
    }
    _revision++;
    await load();
    return saved;
  }

  /// Deletes [expense] (soft delete, so [undoDelete] can bring it back).
  ///
  /// The item is removed from [today] *immediately*, before the database
  /// answers: a swiped-away `Dismissible` must disappear from the list in
  /// the same frame, otherwise Flutter reports an error.
  Future<void> delete(Expense expense) async {
    _today = <Expense>[
      for (final Expense e in _today)
        if (e.id != expense.id) e,
    ];
    notifyListeners();
    await _expenses.delete(expense.id!);
    _revision++;
    await load();
  }

  /// Marks shares as paid back (or not). Used by "Mark as settled" and the
  /// per-expense check boxes on a person's page.
  Future<void> setSettled(Iterable<ExpenseSplit> splits, {
    required bool settled,
  }) async {
    for (final ExpenseSplit s in splits) {
      await _expenses.setSettled(
        expenseId: s.expenseId,
        personId: s.personId,
        settled: settled,
      );
    }
    _revision++; // People, History and details reload
    notifyListeners();
  }

  /// Brings back expenses removed by [delete] (the SnackBar's "Undo").
  Future<void> undoDelete(Iterable<Expense> expenses) async {
    for (final Expense e in expenses) {
      await _expenses.restore(e.id!);
    }
    _revision++;
    await load();
  }
}
