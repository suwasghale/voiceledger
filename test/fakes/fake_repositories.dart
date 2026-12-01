import 'package:voiceledger/data/app_repositories.dart';
import 'package:voiceledger/data/data_exceptions.dart';
import 'package:voiceledger/data/repositories/budget_repository.dart';
import 'package:voiceledger/data/repositories/category_repository.dart';
import 'package:voiceledger/data/repositories/person_repository.dart';
import 'package:voiceledger/data/repositories/sync_repository.dart';
import 'package:voiceledger/data/seed_data.dart';
import 'package:voiceledger/models/budget.dart';
import 'package:voiceledger/models/category.dart';
import 'package:voiceledger/models/expense.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/models/person.dart';
import 'package:voiceledger/models/shared_split.dart';
import 'package:voiceledger/models/sync_operation.dart';
import 'package:voiceledger/utils/clock.dart';
import 'package:voiceledger/utils/date_utils.dart';

import 'fake_expense_repository.dart';

/// In-memory categories: the 9 seed categories with ids 1–9.
class FakeCategoryRepository implements CategoryRepository {
  final List<Category> _items = <Category>[
    for (int i = 0; i < SeedData.categories.length; i++)
      SeedData.categories[i].copyWith(id: i + 1),
  ];

  @override
  Future<List<Category>> getAll() async => List<Category>.of(_items);

  @override
  Future<Category?> getById(int id) async =>
      _items.where((Category c) => c.id == id).firstOrNull;

  @override
  Future<Category?> getByName(String name) async => _items
      .where((Category c) => c.name.toLowerCase() == name.toLowerCase())
      .firstOrNull;

  @override
  Future<Category> add(Category category) async {
    final Category saved = category.copyWith(id: _items.length + 1);
    _items.add(saved);
    return saved;
  }

  @override
  Future<Category> update(Category category) async {
    final int i = _items.indexWhere((Category c) => c.id == category.id);
    if (i < 0) throw NotFoundException('Category ${category.id}');
    return _items[i] = category;
  }

  @override
  Future<void> delete(int id) async =>
      _items.removeWhere((Category c) => c.id == id);
}

/// In-memory people.
class FakePersonRepository implements PersonRepository {
  /// Creates the fake; [hasSplits] mimics the database's foreign key.
  FakePersonRepository({this.hasSplits});

  /// Returns true when a person still has splits (cannot be deleted).
  bool Function(int personId)? hasSplits;

  final List<Person> _items = <Person>[];

  @override
  Future<List<Person>> getAll() async => List<Person>.of(_items);

  @override
  Future<Person?> getById(int id) async =>
      _items.where((Person p) => p.id == id).firstOrNull;

  @override
  Future<Person?> findByName(String name) async => _items
      .where((Person p) => p.name.toLowerCase() == name.trim().toLowerCase())
      .firstOrNull;

  @override
  Future<Person> findOrCreate(String name) async =>
      await findByName(name) ?? await add(name: name);

  @override
  Future<Person> add({
    required String name,
    String? phone,
    String? email,
  }) async {
    final Person p = Person(
      id: _items.length + 1,
      uuid: 'person-${_items.length + 1}',
      name: name.trim(),
      phone: phone,
      email: email,
    );
    _items.add(p);
    return p;
  }

  @override
  Future<Person> update(Person person) async {
    final int i = _items.indexWhere((Person p) => p.id == person.id);
    return _items[i] = person;
  }

  @override
  Future<void> delete(int id) async {
    final Person? p = await getById(id);
    if (p == null) throw NotFoundException('Person $id');
    if (hasSplits?.call(id) ?? false) throw PersonHasSplitsException(p.name);
    _items.removeWhere((Person p) => p.id == id);
  }
}

/// In-memory budgets, keyed by month.
class FakeBudgetRepository implements BudgetRepository {
  final Map<String, Budget> _items = <String, Budget>{};

  @override
  Future<Budget?> getForMonth(DateTime date) async =>
      _items[CalendarUtils.monthKey(date)];

  @override
  Future<Budget> setForMonth(DateTime date, Money amount) async =>
      _items[CalendarUtils.monthKey(date)] = Budget.forDate(date, amount);
}

/// A complete set of fake repositories for widget tests.
AppRepositories fakeRepositories({Clock? clock}) {
  final FakeExpenseRepository expenses = FakeExpenseRepository(clock: clock);
  return AppRepositories(
    expenses: expenses,
    categories: FakeCategoryRepository(),
    people: FakePersonRepository(hasSplits: expenses.personHasSplits),
    budgets: FakeBudgetRepository(),
    sync: FakeSyncRepository(),
  );
}

/// Sync repository that remembers what it was asked to merge.
class FakeSyncRepository implements SyncRepository {
  /// Waiting changes (tests may add some).
  final List<SyncOperation> queue = <SyncOperation>[];

  /// Everything merged, for assertions.
  final List<Object> merged = <Object>[];

  @override
  Future<List<SyncOperation>> pending() async => List<SyncOperation>.of(queue);

  @override
  Future<int> pendingCount() async => queue.length;

  @override
  Future<void> markSent(int operationId) async =>
      queue.removeWhere((SyncOperation op) => op.id == operationId);

  @override
  Future<void> markFailed(int operationId, String error) async {}

  @override
  Future<void> setRemoteId(SyncEntity entity, int localId, int remoteId) async {}

  @override
  Future<MergeResult> mergePerson(Person incoming) async {
    merged.add(incoming);
    return MergeResult.inserted;
  }

  @override
  Future<MergeResult> mergeExpense(
    Expense incoming,
    List<RemoteShare> shares,
  ) async {
    merged.add(incoming);
    return MergeResult.inserted;
  }

  @override
  Future<MergeResult> mergeShared(
    SharedSplit split, {
    required int categoryId,
  }) async {
    merged.add(split);
    return MergeResult.inserted;
  }
}
