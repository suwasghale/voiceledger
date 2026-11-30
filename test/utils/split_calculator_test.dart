import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/models/expense.dart';
import 'package:voiceledger/models/expense_split.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/utils/split_calculator.dart';

void main() {
  const int aarav = 1;
  const int sita = 2;
  const int ram = 3;

  group('equalShares', () {
    test('I paid Rs 850 with Aarav → Aarav owes 425', () {
      expect(
        SplitCalculator.equalShares(
          amount: const Money(85000),
          personIds: <int>[aarav],
        ),
        <int, int>{aarav: 42500},
      );
    });

    test('leftover paisa are paid by me, never by friends', () {
      // Rs 1000 between me, Aarav and Sita: 333.34 / 333.33 / 333.33
      expect(
        SplitCalculator.equalShares(
          amount: const Money(100000),
          personIds: <int>[aarav, sita],
        ),
        <int, int>{aarav: 33333, sita: 33333},
      );
    });

    test('Sita paid Rs 600 for the two of us → I owe Sita 300', () {
      expect(
        SplitCalculator.equalShares(
          amount: const Money(60000),
          personIds: const <int>[],
          paidByPersonId: sita,
        ),
        <int, int>{sita: 30000},
      );
    });

    test('Sita paid Rs 900 for Sita, Ram and me → I owe Sita 300 only', () {
      // Ram's debt to Sita is between them, so it is not stored.
      expect(
        SplitCalculator.equalShares(
          amount: const Money(90000),
          personIds: <int>[ram, sita], // the payer listed again is ignored
          paidByPersonId: sita,
        ),
        <int, int>{sita: 30000},
      );
    });

    test('nobody else involved → no shares', () {
      expect(
        SplitCalculator.equalShares(
          amount: const Money(500),
          personIds: const <int>[],
        ),
        isEmpty,
      );
    });
  });

  group('balances', () {
    Expense expense(int id, {int? paidBy, bool deleted = false}) => Expense(
      id: id,
      uuid: 'u$id',
      amount: const Money(100000),
      categoryId: 1,
      paidByPersonId: paidBy,
      dateTime: DateTime(2026, 11, 30),
      createdAt: DateTime(2026, 11, 30),
      updatedAt: DateTime(2026, 11, 30),
      deleted: deleted,
    );

    ExpenseSplit split(int expenseId, int person, int share,
            {bool settled = false}) =>
        ExpenseSplit(
          expenseId: expenseId,
          personId: person,
          shareMinor: share,
          settled: settled,
        );

    test('positive = they owe me, negative = I owe them', () {
      final Map<int, Money> b = SplitCalculator.balances(
        <({Expense expense, List<ExpenseSplit> splits})>[
          // I paid lunch: Aarav owes 425, Sita owes 425
          (
            expense: expense(1),
            splits: <ExpenseSplit>[split(1, aarav, 42500), split(1, sita, 42500)],
          ),
          // Sita paid dinner: I owe Sita 300
          (expense: expense(2, paidBy: sita), splits: <ExpenseSplit>[
            split(2, sita, 30000),
          ]),
        ],
      );
      expect(b[aarav], const Money(42500));
      expect(b[sita], const Money(12500)); // 425 − 300
    });

    test('settled shares and deleted expenses are ignored', () {
      final Map<int, Money> b = SplitCalculator.balances(
        <({Expense expense, List<ExpenseSplit> splits})>[
          (expense: expense(1), splits: <ExpenseSplit>[
            split(1, aarav, 50000, settled: true),
          ]),
          (expense: expense(2, deleted: true), splits: <ExpenseSplit>[
            split(2, aarav, 70000),
          ]),
        ],
      );
      expect(b, isEmpty); // everyone even → nobody listed
    });

    test('debts between two other people do not affect my balances', () {
      final Map<int, Money> b = SplitCalculator.balances(
        <({Expense expense, List<ExpenseSplit> splits})>[
          // Sita paid; a row for Ram would be Ram ↔ Sita, not me.
          (expense: expense(1, paidBy: sita), splits: <ExpenseSplit>[
            split(1, ram, 20000),
          ]),
        ],
      );
      expect(b, isEmpty);
    });
  });
}
