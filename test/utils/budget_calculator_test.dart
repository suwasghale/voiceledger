import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/utils/budget_calculator.dart';

/// "Safe to spend today" maths, including the awkward calendar edges.
void main() {
  /// Shortcut with amounts in rupees.
  SafeToSpend calc({
    required num budget,
    num spentMonth = 0,
    num spentToday = 0,
    required DateTime now,
  }) => BudgetCalculator.safeToSpend(
    budget: Money.fromMajor(budget),
    spentThisMonth: Money.fromMajor(spentMonth),
    spentToday: Money.fromMajor(spentToday),
    now: now,
  );

  test('mid-month: (budget − spent before today) ÷ days left', () {
    // 30 Nov has 1 day left; 15 Nov has 16 days left (15th..30th).
    final SafeToSpend s = calc(
      budget: 30000,
      spentMonth: 14000,
      now: DateTime(2026, 11, 15, 9),
    );
    expect(s.daysLeft, 16);
    expect(s.dailyAllowance, Money.fromMajor(1000)); // 16000 / 16
    expect(s.safeToday, Money.fromMajor(1000));
    expect(s.remainingBudget, Money.fromMajor(16000));
    expect(s.todayProgress, 0);
  });

  test('spending today lowers "safe today" rupee for rupee', () {
    final SafeToSpend s = calc(
      budget: 30000,
      spentMonth: 14300, // 14000 before today + 300 today
      spentToday: 300,
      now: DateTime(2026, 11, 15),
    );
    expect(s.dailyAllowance, Money.fromMajor(1000)); // unchanged all day
    expect(s.safeToday, Money.fromMajor(700));
    expect(s.todayProgress, closeTo(0.3, 1e-9));
  });

  test('first day of the month: the whole month is left', () {
    final SafeToSpend s = calc(budget: 31000, now: DateTime(2026, 12, 1));
    expect(s.daysLeft, 31);
    expect(s.dailyAllowance, Money.fromMajor(1000));
  });

  test('last day of the month: everything left can be spent today', () {
    final SafeToSpend s = calc(
      budget: 30000,
      spentMonth: 27500,
      now: DateTime(2026, 11, 30, 23, 59),
    );
    expect(s.daysLeft, 1);
    expect(s.safeToday, Money.fromMajor(2500));
  });

  test('leap year: 29 Feb 2028 is the last day of February', () {
    expect(calc(budget: 100, now: DateTime(2028, 2, 29)).daysLeft, 1);
    expect(calc(budget: 100, now: DateTime(2028, 2, 28)).daysLeft, 2);
    // Non-leap year: 28 Feb is already the last day.
    expect(calc(budget: 100, now: DateTime(2027, 2, 28)).daysLeft, 1);
  });

  test('allowance is rounded DOWN to the paisa (never promise too much)', () {
    // Rs 100 over 3 days = 33.333… → 33.33
    final SafeToSpend s = calc(budget: 100, now: DateTime(2026, 11, 28));
    expect(s.daysLeft, 3);
    expect(s.dailyAllowance.minor, 3333);
  });

  test('over budget: allowance is 0 and "safe today" goes negative', () {
    final SafeToSpend s = calc(
      budget: 20000,
      spentMonth: 21000,
      spentToday: 500,
      now: DateTime(2026, 11, 20),
    );
    expect(s.isOverBudget, isTrue);
    expect(s.dailyAllowance, const Money.zero());
    expect(s.safeToday, Money.fromMajor(-500));
    expect(s.isOverToday, isTrue);
    expect(s.todayProgress, 1);
    expect(s.remainingBudget, Money.fromMajor(-1000));
  });

  test('over today\'s allowance but still within the month budget', () {
    final SafeToSpend s = calc(
      budget: 30000,
      spentMonth: 3000,
      spentToday: 3000,
      now: DateTime(2026, 11, 1),
    );
    expect(s.isOverBudget, isFalse);
    expect(s.dailyAllowance, Money.fromMajor(1000));
    expect(s.isOverToday, isTrue);
    expect(s.safeToday, Money.fromMajor(-2000));
  });

  test('zero budget: nothing is safe to spend', () {
    final SafeToSpend s = calc(budget: 0, now: DateTime(2026, 11, 10));
    expect(s.dailyAllowance, const Money.zero());
    expect(s.todayProgress, 0);
  });
}
