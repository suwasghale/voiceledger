import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/providers/budget_provider.dart';
import 'package:voiceledger/utils/budget_calculator.dart';

import '../fakes/fake_repositories.dart';

void main() {
  final DateTime now = DateTime(2026, 11, 15, 12);
  late BudgetProvider provider;
  late int notifications;

  setUp(() {
    provider = BudgetProvider(FakeBudgetRepository(), clock: () => now);
    notifications = 0;
    provider.addListener(() => notifications++);
  });

  test('no budget → no "safe to spend" yet', () async {
    await provider.load();
    expect(provider.hasBudget, isFalse);
    expect(provider.safeToSpend, isNull);
  });

  test('setBudget() + updateSpending() give the safe-to-spend result',
      () async {
    await provider.setBudget(Money.fromMajor(30000));
    provider.updateSpending(
      month: Money.fromMajor(14300),
      today: Money.fromMajor(300),
    );

    final SafeToSpend safe = provider.safeToSpend!;
    expect(safe.daysLeft, 16);
    expect(safe.dailyAllowance, Money.fromMajor(1000));
    expect(safe.safeToday, Money.fromMajor(700));
    expect(notifications, 2);
  });

  test('updateSpending() with the same totals does not notify again', () {
    provider.updateSpending(month: const Money(5), today: const Money(5));
    provider.updateSpending(month: const Money(5), today: const Money(5));
    expect(notifications, 1);
  });
}
