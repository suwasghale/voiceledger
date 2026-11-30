import 'package:voiceledger/data/database_helper.dart';
import 'package:voiceledger/data/repositories/expense_repository.dart';
import 'package:voiceledger/data/repositories/sqlite_category_repository.dart';
import 'package:voiceledger/data/repositories/sqlite_expense_repository.dart';
import 'package:voiceledger/data/repositories/sqlite_person_repository.dart';
import 'package:voiceledger/models/person.dart';

import '../fakes/fake_expense_repository.dart';
import '../helpers/test_database.dart';
import 'expense_repository_contract.dart';

/// Runs the expense-repository contract against both implementations.
void main() {
  expenseRepositoryContract('SQLite', _SqliteHarness.new);
  expenseRepositoryContract('Fake', _FakeHarness.new);
}

class _SqliteHarness implements ExpenseRepoHarness {
  late DatabaseHelper _db;
  late SqliteExpenseRepository _repo;
  late SqlitePersonRepository _people;
  DateTime _now = testNow;

  @override
  late int foodId;

  @override
  late int transportId;

  @override
  ExpenseRepository get repo => _repo;

  @override
  set now(DateTime time) => _now = time;

  @override
  Future<void> setUp() async {
    _db = newTestDatabase();
    _repo = SqliteExpenseRepository(_db, clock: () => _now);
    _people = SqlitePersonRepository(_db, clock: () => _now);
    final SqliteCategoryRepository categories = SqliteCategoryRepository(_db);
    foodId = (await categories.getByName('Food'))!.id!;
    transportId = (await categories.getByName('Transport'))!.id!;
  }

  @override
  Future<int> newPerson(String name) async {
    final Person p = await _people.add(name: name);
    return p.id!;
  }

  @override
  Future<void> tearDown() => _db.close();
}

class _FakeHarness implements ExpenseRepoHarness {
  late FakeExpenseRepository _repo;
  DateTime _now = testNow;
  int _nextPerson = 1;

  @override
  int get foodId => 1;

  @override
  int get transportId => 3;

  @override
  ExpenseRepository get repo => _repo;

  @override
  set now(DateTime time) => _now = time;

  @override
  Future<void> setUp() async {
    _repo = FakeExpenseRepository(clock: () => _now);
  }

  @override
  Future<int> newPerson(String name) async => _nextPerson++;

  @override
  Future<void> tearDown() async {}
}
