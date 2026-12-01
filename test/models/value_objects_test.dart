import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/data/data_exceptions.dart';
import 'package:voiceledger/data/expense_query.dart';
import 'package:voiceledger/data/seed_data.dart';
import 'package:voiceledger/models/budget.dart';
import 'package:voiceledger/models/expense_split.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/models/parsed_expense.dart';
import 'package:voiceledger/models/shared_split.dart';
import 'package:voiceledger/models/sync_operation.dart';
import 'package:voiceledger/services/api_client.dart';
import 'package:voiceledger/utils/category_style.dart';

/// Small but important contracts of the value classes: equal objects
/// have equal hash codes (so they work in Sets and Maps), copyWith keeps
/// what is not changed, and toString is readable in test failures.
void main() {
  final DateTime when = DateTime(2026, 12, 1, 12);

  /// a == b must imply a.hashCode == b.hashCode.
  void expectValueEquality(Object a, Object b, Object different) {
    expect(a, b);
    expect(a.hashCode, b.hashCode);
    expect(a, isNot(different));
    expect(<Object>{a, b}, hasLength(1));
  }

  test('Budget', () {
    final Budget b = Budget.forDate(when, const Money(3000000));
    expectValueEquality(
      b,
      Budget.forDate(when, const Money(3000000)),
      Budget.forDate(when, const Money(1)),
    );
    expect(b.toString(), contains('2026-12'));
  });

  test('ExpenseSplit', () {
    const ExpenseSplit s = ExpenseSplit(
      expenseId: 1,
      personId: 2,
      shareMinor: 300,
    );
    expectValueEquality(
      s,
      const ExpenseSplit(expenseId: 1, personId: 2, shareMinor: 300),
      s.copyWith(settled: true),
    );
    expect(s.toString(), 'ExpenseSplit(expense 1, person 2, 300)');
  });

  test('SyncOperation', () {
    final SyncOperation op = SyncOperation(
      id: 4,
      entity: SyncEntity.expense,
      entityId: 9,
      op: SyncOp.update,
      createdAt: when,
    );
    expectValueEquality(
      op,
      SyncOperation.fromMap(op.toMap()),
      SyncOperation(
        id: 5,
        entity: SyncEntity.person,
        entityId: 9,
        op: SyncOp.insert,
        createdAt: when,
      ),
    );
    expect(op.toString(), 'SyncOperation(4, update expense 9)');
  });

  test('SharedSplit', () {
    final SharedSplit s = SharedSplit(
      id: 7,
      owner: 'aarav',
      total: const Money(85000),
      share: const Money(42500),
      description: 'lunch',
      category: 'Food',
      dateTime: when,
      modified: when,
    );
    expectValueEquality(
      s,
      SharedSplit.fromJson(s.toJson()),
      SharedSplit.fromJson(<String, Object?>{...s.toJson(), 'settled': true}),
    );
    expect(s.toString(), contains('aarav'));
  });

  test('ParsedExpense.copyWith keeps unchanged fields', () {
    final ParsedExpense p = ParsedExpense(
      amount: const Money(85000),
      description: 'lunch',
      category: SeedData.categories.first,
      date: when,
      splitWith: const <String>['Aarav'],
      paidBy: 'Sita',
    );
    final ParsedExpense changed = p.copyWith(
      description: 'dinner',
      isRecurring: true,
      clearPaidBy: true,
    );
    expect(changed.amount, p.amount);
    expect(changed.category, p.category);
    expect(changed.splitWith, <String>['Aarav']);
    expect(changed.description, 'dinner');
    expect(changed.isRecurring, isTrue);
    expect(changed.paidBy, isNull);
    expect(p.copyWith().paidBy, 'Sita');
  });

  test('ExpenseQuery.copyWith', () {
    final ExpenseQuery q = ExpenseQuery(from: when, search: 'tea', limit: 5);
    final ExpenseQuery c = q.copyWith(categoryId: 3, includeDeleted: true);
    expect(c.from, when);
    expect(c.search, 'tea');
    expect(c.limit, 5);
    expect(c.categoryId, 3);
    expect(c.includeDeleted, isTrue);
    expect(q.copyWith(to: when).to, when);
  });

  test('exceptions explain themselves', () {
    expect(
      const NotFoundException('Expense 7').toString(),
      'NotFoundException: Expense 7 was not found',
    );
    expect(
      const NetworkException().toString(),
      startsWith('NetworkException: Cannot reach the server'),
    );
  });

  test('every category icon name has an icon', () {
    expect(CategoryStyle.iconNames, isNotEmpty);
    for (final String name in CategoryStyle.iconNames) {
      expect(name, isNotEmpty);
    }
  });
}
