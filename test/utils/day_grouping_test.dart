import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/data/seed_data.dart';
import 'package:voiceledger/models/expense.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/utils/day_grouping.dart';

void main() {
  Expense at(DateTime when, int minor, {String currency = 'NPR'}) => Expense(
    id: when.millisecondsSinceEpoch,
    uuid: 'u',
    amount: Money(minor, currency: currency),
    categoryId: 1,
    dateTime: when,
    createdAt: when,
    updatedAt: when,
    description: 'lunch',
  );

  test('groups consecutive expenses by calendar day, with totals', () {
    final List<DayGroup> groups = DayGrouping.group(<Expense>[
      at(DateTime(2026, 11, 30, 20), 300),
      at(DateTime(2026, 11, 30, 9), 200),
      at(DateTime(2026, 11, 29, 23, 59), 100),
      at(DateTime(2026, 11, 28), 50, currency: 'USD'), // other currency
    ]);
    expect(groups.map((DayGroup g) => g.day.day), <int>[30, 29, 28]);
    expect(groups[0].items, hasLength(2));
    expect(groups[0].total, const Money(500));
    expect(groups[2].total, const Money.zero()); // USD not added to NPR
    expect(DayGrouping.group(const <Expense>[]), isEmpty);
  });

  test('labels: Today, Yesterday (across a month), weekday, other year', () {
    final DateTime now = DateTime(2026, 12, 1, 10);
    expect(DayGrouping.label(DateTime(2026, 12, 1, 23), now), 'Today');
    expect(DayGrouping.label(DateTime(2026, 11, 30), now), 'Yesterday');
    expect(DayGrouping.label(DateTime(2026, 11, 23), now), 'Mon 23 Nov');
    expect(DayGrouping.label(DateTime(2025, 12, 12), now), 'Fri 12 Dec 2025');
  });

  test('share text is one readable line', () {
    final String text = DayGrouping.shareText(
      at(DateTime(2026, 11, 30, 12), 85000),
      SeedData.categories.first,
    );
    expect(
      text,
      'Rs 850 · Lunch · Food · Mon 30 Nov 2026 (shared from VoiceLedger)',
    );
  });
}
