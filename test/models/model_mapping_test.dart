import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/models/budget.dart';
import 'package:voiceledger/models/category.dart';
import 'package:voiceledger/models/expense.dart';
import 'package:voiceledger/models/expense_split.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/models/payment_method.dart';
import 'package:voiceledger/models/person.dart';
import 'package:voiceledger/models/sync_operation.dart';

/// Every model must survive a round trip: object → Map/JSON → object.
void main() {
  final DateTime when = DateTime(2026, 11, 30, 12, 30);

  final Expense expense = Expense(
    id: 7,
    uuid: '3f1c9e2a-7b4d-4c8e-9a51-2d6f0b7e8c13',
    amount: const Money(85050),
    description: 'lunch and coffee',
    categoryId: 1,
    paidByPersonId: 2,
    paymentMethod: PaymentMethod.wallet,
    dateTime: when,
    lat: 27.7172,
    lng: 85.3240,
    photoPath: '/data/receipts/7.jpg',
    isRecurring: true,
    createdAt: when,
    updatedAt: when,
    remoteId: 42,
  );

  group('Expense', () {
    test('toMap() uses snake_case columns, ints for bools, ISO UTC dates', () {
      final Map<String, Object?> map = expense.toMap();
      expect(map['amount_minor'], 85050);
      expect(map['currency'], 'NPR');
      expect(map['payment_method'], 'wallet');
      expect(map['is_recurring'], 1);
      expect(map['deleted'], 0);
      expect(map['date_time'], endsWith('Z'));
    });

    test('fromMap(toMap()) gives back an equal expense', () {
      expect(Expense.fromMap(expense.toMap()), expense);
    });

    test('toJson()/fromJson() round trip (category by name)', () {
      final Map<String, Object?> json = expense.toJson(categoryName: 'Food');
      expect(json['category'], 'Food');
      expect(json['is_recurring'], isTrue);
      expect(json.containsKey('photo_path'), isFalse); // phone-only

      final Expense back = Expense.fromJson(
        <String, Object?>{...json, 'id': 42},
        categoryId: 1,
      );
      expect(back.uuid, expense.uuid);
      expect(back.amount, expense.amount);
      expect(back.remoteId, 42);
      expect(back.dateTime.millisecondsSinceEpoch,
          when.millisecondsSinceEpoch);
    });

    test('copyWith() can clear the payer, the location and the photo', () {
      final Expense cleared = expense.copyWith(
        clearPaidBy: true,
        clearLocation: true,
        clearPhoto: true,
      );
      expect(cleared.paidByMe, isTrue);
      expect(cleared.hasLocation, isFalse);
      expect(cleared.photoPath, isNull);
      expect(cleared.uuid, expense.uuid); // the UUID never changes
    });
  });

  test('Category stores keywords as comma-separated text', () {
    const Category food = Category(
      id: 1,
      name: 'Food',
      color: 0xFFEF6C00,
      icon: 'restaurant',
      keywords: <String>['lunch', 'dinner'],
    );
    expect(food.toMap()['keywords'], 'lunch,dinner');
    expect(Category.fromMap(food.toMap()), food);
    expect(
      Category.splitKeywords(' Lunch, ,DINNER,lunch '),
      <String>['lunch', 'dinner'],
    );
  });

  test('Person map and JSON round trips', () {
    const Person aarav = Person(
      id: 3,
      uuid: 'u-1',
      name: 'Aarav',
      email: 'aarav@example.com',
      remoteId: 9,
    );
    expect(Person.fromMap(aarav.toMap()), aarav);
    final Person fromJson = Person.fromJson(<String, Object?>{
      ...aarav.toJson(),
      'id': 9,
    });
    expect(fromJson.uuid, 'u-1');
    expect(fromJson.remoteId, 9);
  });

  test('ExpenseSplit, Budget and SyncOperation round trips', () {
    const ExpenseSplit split = ExpenseSplit(
      expenseId: 7,
      personId: 3,
      shareMinor: 42525,
      settled: true,
    );
    expect(ExpenseSplit.fromMap(split.toMap()), split);
    expect(
      split.toJson(expenseUuid: 'e', personUuid: 'p')['share_minor'],
      42525,
    );

    final Budget budget = Budget.forDate(when, const Money(3000000));
    expect(budget.month, '2026-11');
    expect(Budget.fromMap(budget.toMap()), budget);

    final SyncOperation op = SyncOperation(
      id: 1,
      entity: SyncEntity.expense,
      entityId: 7,
      op: SyncOp.delete,
      createdAt: when,
    );
    expect(SyncOperation.fromMap(op.toMap()), op);
  });

  test('PaymentMethod.fromName falls back to cash for unknown values', () {
    expect(PaymentMethod.fromName('card'), PaymentMethod.card);
    expect(PaymentMethod.fromName('bitcoin'), PaymentMethod.cash);
    expect(PaymentMethod.fromName(null), PaymentMethod.cash);
  });
}
