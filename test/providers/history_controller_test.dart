import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/models/expense.dart';
import 'package:voiceledger/models/expense_draft.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/providers/history_controller.dart';

import '../fakes/fake_expense_repository.dart';

void main() {
  late FakeExpenseRepository repo;
  late HistoryController history;

  Future<Expense> add(String description, int categoryId, DateTime at) =>
      repo.add(
        ExpenseDraft(
          amount: const Money(1000),
          categoryId: categoryId,
          dateTime: at,
          description: description,
        ),
      );

  setUp(() async {
    repo = FakeExpenseRepository();
    await add('lunch', 1, DateTime(2026, 11, 30, 12));
    await add('taxi home', 3, DateTime(2026, 11, 29, 22));
    await add('dinner', 1, DateTime(2026, 11, 28, 20));
    history = HistoryController(repo);
    await history.load();
  });
  tearDown(() => history.dispose());

  test('loads everything, newest first', () {
    expect(
      history.items.map((Expense e) => e.description),
      <String>['lunch', 'taxi home', 'dinner'],
    );
    expect(history.isLoading, isFalse);
  });

  test('search waits 250 ms after typing, then filters', () async {
    history.setSearch('TAX');
    expect(history.items, hasLength(3)); // not yet – debounced
    await Future<void>.delayed(const Duration(milliseconds: 350));
    expect(history.items.single.description, 'taxi home');
  });

  test('category filter and pre-filtered controller', () async {
    history.setCategory(1);
    await Future<void>.delayed(Duration.zero);
    expect(history.items, hasLength(2));

    final HistoryController food = HistoryController(repo, categoryId: 1);
    await food.load();
    expect(food.categoryId, 1);
    expect(food.items, hasLength(2));
    food.dispose();
  });

  test('a new revision reloads; selection is dropped if the item is gone',
      () async {
    history.select(history.items.first.id);
    await repo.delete(history.items.first.id!);
    history.onDataChanged(5);
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    expect(history.items, hasLength(2));
    expect(history.selectedId, isNull);
  });
}
