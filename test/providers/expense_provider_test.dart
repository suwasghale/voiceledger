import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/data/expense_query.dart';
import 'package:voiceledger/data/seed_data.dart';
import 'package:voiceledger/models/category.dart';
import 'package:voiceledger/models/expense.dart';
import 'package:voiceledger/models/expense_draft.dart';
import 'package:voiceledger/models/expense_split.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/models/person.dart';
import 'package:voiceledger/parser/expense_parser.dart';
import 'package:voiceledger/providers/expense_provider.dart';

import '../fakes/fake_expense_repository.dart';
import '../fakes/fake_repositories.dart';

/// ExpenseProvider tested with fakes: no database, no widgets.
void main() {
  final DateTime now = DateTime(2026, 11, 15, 12);
  late FakeExpenseRepository expenses;
  late FakePersonRepository people;
  late ExpenseProvider provider;
  late int notifications;

  final List<Category> categories = <Category>[
    for (int i = 0; i < SeedData.categories.length; i++)
      SeedData.categories[i].copyWith(id: i + 1),
  ];
  final ExpenseParser parser = ExpenseParser(
    categories: categories,
    clock: () => now,
  );

  Future<Expense> addOn(DateTime at, int rupees) => expenses.add(
    ExpenseDraft(amount: Money.fromMajor(rupees), categoryId: 1, dateTime: at),
  );

  setUp(() {
    expenses = FakeExpenseRepository(clock: () => now);
    people = FakePersonRepository();
    provider = ExpenseProvider(
      expenses: expenses,
      people: people,
      clock: () => now,
    );
    notifications = 0;
    provider.addListener(() => notifications++);
  });

  test('load() reads today\'s list and this month\'s totals', () async {
    await addOn(DateTime(2026, 11, 15, 9), 300); // today
    await addOn(DateTime(2026, 11, 3), 1000); // this month
    await addOn(DateTime(2026, 10, 31), 5000); // last month

    await provider.load();

    expect(provider.today, hasLength(1));
    expect(provider.todaySpent, Money.fromMajor(300));
    expect(provider.monthSpent, Money.fromMajor(1300));
    expect(provider.isLoading, isFalse);
    expect(provider.error, isNull);
    expect(notifications, greaterThanOrEqualTo(2)); // loading + done
  });

  test('addParsed() creates people and an equal split', () async {
    await provider.addParsed(
      parser.parse('Paid 850 for lunch and coffee, split with Aarav'),
    );

    final Person aarav = (await people.findByName('aarav'))!;
    final Expense saved = provider.today.single;
    final List<ExpenseSplit> splits = await expenses.splitsFor(saved.id!);
    expect(splits.single.personId, aarav.id);
    expect(splits.single.shareMinor, 42500);
    expect(provider.todaySpent, Money.fromMajor(850));
    expect(provider.revision, 1);
  });

  test('addParsed() with another payer stores what I owe them', () async {
    await provider.addParsed(parser.parse('Sita paid 600 for dinner'));

    final Expense saved = provider.today.single;
    final Person sita = (await people.findByName('Sita'))!;
    expect(saved.paidByPersonId, sita.id);
    expect((await expenses.splitsFor(saved.id!)).single.shareMinor, 30000);
  });

  test('addParsed() saves several items from one sentence', () async {
    final List<Expense> saved = await provider.addParsed(
      parser.parse('Spent 1200 on groceries and 300 on taxi'),
    );
    expect(saved, hasLength(2));
    expect(provider.today, hasLength(2));
    expect(provider.todaySpent, Money.fromMajor(1500));
  });

  test('delete() removes the row at once; undoDelete() brings it back',
      () async {
    final Expense lunch = await addOn(DateTime(2026, 11, 15, 9), 300);
    await provider.load();

    final Future<void> deleting = provider.delete(lunch);
    // Synchronously gone – before the repository has even answered.
    expect(provider.today, isEmpty);
    await deleting;
    expect(provider.todaySpent, const Money.zero());

    await provider.undoDelete(<Expense>[lunch]);
    expect(provider.today.single.id, lunch.id);
    expect(provider.todaySpent, Money.fromMajor(300));
  });

  test('a failing repository sets error instead of crashing', () async {
    final ExpenseProvider broken = ExpenseProvider(
      expenses: _BrokenRepository(),
      people: people,
      clock: () => now,
    );
    await broken.load();
    expect(broken.error, isA<StateError>());
    expect(broken.isLoading, isFalse);
  });
}

class _BrokenRepository extends FakeExpenseRepository {
  @override
  Future<List<Expense>> list([ExpenseQuery query = const ExpenseQuery()]) =>
      Future<List<Expense>>.error(StateError('disk on fire'));
}
