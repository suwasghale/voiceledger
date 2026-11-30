import 'package:voiceledger/data/data_exceptions.dart';
import 'package:voiceledger/data/expense_query.dart';
import 'package:voiceledger/data/repositories/expense_repository.dart';
import 'package:voiceledger/models/expense.dart';
import 'package:voiceledger/models/expense_draft.dart';
import 'package:voiceledger/models/expense_split.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/utils/clock.dart';

/// An in-memory [ExpenseRepository] for fast tests of providers and
/// screens (no database at all).
///
/// It passes the same contract tests as the SQLite version
/// (test/data/expense_repository_contract.dart), so code tested against
/// the fake works the same against the real repository.
class FakeExpenseRepository implements ExpenseRepository {
  /// Creates an empty fake. [clock] controls "now".
  FakeExpenseRepository({Clock? clock}) : _clock = clock ?? systemClock;

  final Clock _clock;
  final Map<int, Expense> _expenses = <int, Expense>{};
  final Map<int, List<ExpenseSplit>> _splits = <int, List<ExpenseSplit>>{};
  int _nextId = 1;
  int _uuidCounter = 0;
  int _pending = 0;

  @override
  Future<Expense> add(ExpenseDraft draft) async {
    _validate(draft.amount, draft.shares);
    final DateTime now = _clock();
    final int id = _nextId++;
    final Expense expense = Expense(
      id: id,
      uuid: 'fake-uuid-${_uuidCounter++}',
      amount: draft.amount,
      description: draft.description.trim(),
      categoryId: draft.categoryId,
      paidByPersonId: draft.paidByPersonId,
      paymentMethod: draft.paymentMethod,
      dateTime: draft.dateTime,
      lat: draft.lat,
      lng: draft.lng,
      photoPath: draft.photoPath,
      isRecurring: draft.isRecurring,
      createdAt: now,
      updatedAt: now,
    );
    _expenses[id] = expense;
    _splits[id] = <ExpenseSplit>[
      for (final MapEntry<int, int> e in draft.shares.entries)
        ExpenseSplit(expenseId: id, personId: e.key, shareMinor: e.value),
    ];
    _pending++;
    return expense;
  }

  @override
  Future<Expense> update(Expense expense, {Map<int, int>? shares}) async {
    final int? id = expense.id;
    if (id == null || !_expenses.containsKey(id)) {
      throw NotFoundException('Expense $id');
    }
    final Map<int, ExpenseSplit> old = <int, ExpenseSplit>{
      for (final ExpenseSplit s in _splits[id]!) s.personId: s,
    };
    _validate(
      expense.amount,
      shares ??
          <int, int>{
            for (final ExpenseSplit s in old.values) s.personId: s.shareMinor,
          },
    );
    final Expense changed = expense.copyWith(updatedAt: _clock());
    _expenses[id] = changed;
    if (shares != null) {
      _splits[id] = <ExpenseSplit>[
        for (final MapEntry<int, int> e in shares.entries)
          ExpenseSplit(
            expenseId: id,
            personId: e.key,
            shareMinor: e.value,
            settled:
                old[e.key]?.shareMinor == e.value &&
                (old[e.key]?.settled ?? false),
          ),
      ];
    }
    _pending++;
    return changed;
  }

  @override
  Future<void> delete(int id) async => _setDeleted(id, deleted: true);

  @override
  Future<void> restore(int id) async => _setDeleted(id, deleted: false);

  void _setDeleted(int id, {required bool deleted}) {
    final Expense? e = _expenses[id];
    if (e == null) throw NotFoundException('Expense $id');
    _expenses[id] = e.copyWith(deleted: deleted, updatedAt: _clock());
    _pending++;
  }

  @override
  Future<Expense?> getById(int id) async => _expenses[id];

  @override
  Future<List<Expense>> list([
    ExpenseQuery query = const ExpenseQuery(),
  ]) async {
    final String search = query.search?.trim().toLowerCase() ?? '';
    final List<Expense> result =
        _expenses.values.where((Expense e) {
          if (!query.includeDeleted && e.deleted) return false;
          if (query.from != null && e.dateTime.isBefore(query.from!)) {
            return false;
          }
          if (query.to != null && !e.dateTime.isBefore(query.to!)) {
            return false;
          }
          if (query.categoryId != null && e.categoryId != query.categoryId) {
            return false;
          }
          if (search.isNotEmpty &&
              !e.description.toLowerCase().contains(search)) {
            return false;
          }
          return true;
        }).toList()..sort((Expense a, Expense b) {
          final int byDate = b.dateTime.compareTo(a.dateTime);
          return byDate != 0 ? byDate : b.id!.compareTo(a.id!);
        });
    return query.limit == null ? result : result.take(query.limit!).toList();
  }

  @override
  Future<List<ExpenseSplit>> splitsFor(int expenseId) async =>
      List<ExpenseSplit>.of(_splits[expenseId] ?? const <ExpenseSplit>[])
        ..sort((ExpenseSplit a, ExpenseSplit b) => a.personId - b.personId);

  @override
  Future<List<ExpenseSplit>> splitsForPerson(int personId) async =>
      <ExpenseSplit>[
        for (final Expense e in await list())
          ..._splits[e.id]!.where((ExpenseSplit s) => s.personId == personId),
      ];

  @override
  Future<void> setSettled({
    required int expenseId,
    required int personId,
    required bool settled,
  }) async {
    final List<ExpenseSplit>? splits = _splits[expenseId];
    final int index =
        splits?.indexWhere((ExpenseSplit s) => s.personId == personId) ?? -1;
    if (index < 0) {
      throw NotFoundException('Split of expense $expenseId / $personId');
    }
    splits![index] = splits[index].copyWith(settled: settled);
    _pending++;
  }

  @override
  Future<Money> totalSpent({
    required DateTime from,
    required DateTime to,
    String? currency,
  }) async {
    final String c = currency ?? Money.defaultCurrency;
    final List<Expense> inRange = await list(ExpenseQuery(from: from, to: to));
    return inRange
        .where((Expense e) => e.amount.currency == c)
        .fold<Money>(Money.zero(currency: c), (Money s, Expense e) => s + e.amount);
  }

  @override
  Future<Map<int, Money>> totalsByCategory({
    required DateTime from,
    required DateTime to,
    String? currency,
  }) async {
    final String c = currency ?? Money.defaultCurrency;
    final Map<int, Money> totals = <int, Money>{};
    for (final Expense e in await list(ExpenseQuery(from: from, to: to))) {
      if (e.amount.currency != c) continue;
      totals[e.categoryId] =
          (totals[e.categoryId] ?? Money.zero(currency: c)) + e.amount;
    }
    return totals;
  }

  @override
  Future<int> pendingSyncCount() async => _pending;

  /// True when any split (of any expense, even deleted) names [personId] –
  /// the same rule as SQLite's ON DELETE RESTRICT.
  bool personHasSplits(int personId) => _splits.values.any(
    (List<ExpenseSplit> list) =>
        list.any((ExpenseSplit s) => s.personId == personId),
  );

  void _validate(Money amount, Map<int, int> shares) {
    if (amount.minor <= 0) {
      throw const InvalidDataException('Amount must be more than zero');
    }
    if (shares.values.any((int s) => s < 0)) {
      throw const InvalidDataException('A share cannot be negative');
    }
    if (shares.values.fold(0, (int a, int b) => a + b) > amount.minor) {
      throw const InvalidDataException(
        'The shares add up to more than the expense',
      );
    }
  }
}
