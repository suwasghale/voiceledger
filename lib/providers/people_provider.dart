import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../data/repositories/expense_repository.dart';
import '../data/repositories/person_repository.dart';
import '../models/expense.dart';
import '../models/expense_split.dart';
import '../models/money.dart';
import '../models/person.dart';
import '../models/person_summary.dart';
import '../utils/split_calculator.dart';

/// Everyone you share costs with, and who owes whom.
///
/// Reloads automatically (through a `ChangeNotifierProxyProvider2` in
/// app.dart) when an expense changes or the currency setting changes.
class PeopleProvider extends ChangeNotifier {
  /// Creates the provider. Callers pass `people:` and `expenses:`.
  PeopleProvider({required this._people, required this._expenses});

  final PersonRepository _people;
  final ExpenseRepository _expenses;

  List<PersonSummary> _summaries = const <PersonSummary>[];
  bool _loading = true;
  Object? _error;
  String _currency = Money.defaultCurrency;
  int _seenRevision = -1;

  /// Everyone, biggest debts first, then alphabetically.
  List<PersonSummary> get summaries => _summaries;

  /// True during the first load.
  bool get isLoading => _loading;

  /// Last error, or null.
  Object? get error => _error;

  /// Total others owe me.
  Money get owedToMe => _sum((Money b) => !b.isNegative);

  /// Total I owe others (as a positive amount).
  Money get iOwe => -_sum((Money b) => b.isNegative);

  Money _sum(bool Function(Money) include) => _summaries
      .map((PersonSummary s) => s.balance)
      .where(include)
      .fold(Money.zero(currency: _currency), (Money a, Money b) => a + b);

  /// The summary for one person, or null.
  PersonSummary? byId(int personId) {
    for (final PersonSummary s in _summaries) {
      if (s.person.id == personId) return s;
    }
    return null;
  }

  /// Called by the proxy provider with ExpenseProvider's revision and the
  /// currency from Settings; reloads only when one of them changed.
  void update({required int revision, required String currency}) {
    if (revision == _seenRevision && currency == _currency) return;
    _seenRevision = revision;
    _currency = currency;
    Future<void>.microtask(load); // never notify during build
  }

  /// Reads people, their splits and the matching expenses.
  Future<void> load() async {
    _error = null;
    try {
      final List<PersonSummary> result = <PersonSummary>[];
      final Map<int, Expense?> expenseCache = <int, Expense?>{};
      for (final Person p in await _people.getAll()) {
        final List<SharedItem> items = <SharedItem>[];
        for (final ExpenseSplit s in await _expenses.splitsForPerson(p.id!)) {
          final Expense? e = expenseCache[s.expenseId] ??= await _expenses
              .getById(s.expenseId);
          // Only this currency (rupees and dollars are never mixed).
          if (e == null || e.amount.currency != _currency) continue;
          items.add((expense: e, split: s));
        }
        final Money balance =
            SplitCalculator.balances(
              <({Expense expense, List<ExpenseSplit> splits})>[
                for (final SharedItem i in items)
                  (expense: i.expense, splits: <ExpenseSplit>[i.split]),
              ],
              currency: _currency,
            )[p.id] ??
            Money.zero(currency: _currency);
        result.add(PersonSummary(person: p, balance: balance, items: items));
      }
      result.sort((PersonSummary a, PersonSummary b) {
        final int byDebt = b.balance.minor.abs().compareTo(a.balance.minor.abs());
        return byDebt != 0
            ? byDebt
            : a.person.name.toLowerCase().compareTo(b.person.name.toLowerCase());
      });
      _summaries = result;
    } on Object catch (e) {
      _error = e;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  /// Adds someone by hand (People tab → "Add person").
  Future<Person> addPerson({
    required String name,
    String? phone,
    String? email,
  }) async {
    final Person p = await _people.add(name: name, phone: phone, email: email);
    await load();
    return p;
  }

  /// Saves changes to a person.
  Future<void> updatePerson(Person person) async {
    await _people.update(person);
    await load();
  }

  /// Deletes a person. Throws `PersonHasSplitsException` while they still
  /// share expenses.
  Future<void> deletePerson(int personId) async {
    await _people.delete(personId);
    await load();
  }
}
