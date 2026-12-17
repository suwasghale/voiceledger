import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/data/app_repositories.dart';
import 'package:voiceledger/data/ledger_reports.dart';
import 'package:voiceledger/data/seed_data.dart';
import 'package:voiceledger/models/expense_draft.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/parser/expense_parser.dart';
import 'package:voiceledger/services/api_client.dart';
import 'package:voiceledger/services/sync_session.dart';

import '../fakes/memory_settings_store.dart';
import '../helpers/test_database.dart';

void main() {
  test('spoken and typed Nepali map to two separate amounts', () {
    final parser = ExpenseParser(categories: SeedData.categories);
    for (final input in [
      'आज पेट्रोलमा पाँच सय, अनि चियामा पचास',
      'petrol ma panch saya ra chiya pachas',
      'पेट्रोल ५०० अनि tea ५०',
      'petrol 500 and chiya 50',
    ]) {
      final items = parser.parse(input);
      expect(items.map((e) => e.amount.minor), [50000, 5000], reason: input);
      expect(items.map((e) => e.category.name), ['Transport', 'Food']);
    }
    expect(parser.parse('खाजा पन्ध्र सय').single.amount.minor, 150000);
    expect(parser.parse('taxi १,२००').single.amount.minor, 120000);
  });

  test(
    '50 mixed-language transcript combinations preserve amounts and categories',
    () {
      final parser = ExpenseParser(categories: SeedData.categories);
      const categories = {
        'चिया': 'Food',
        'petrol': 'Transport',
        'tarkari': 'Groceries',
        'बिजुली': 'Bills',
        'औषधि': 'Health',
      };
      const amounts = {
        'पचास': 50,
        'डेढ सय': 150,
        'दुई सय पचास': 250,
        '२ सय पचास': 250,
        '१,२००': 1200,
        'पन्ध्र सय': 1500,
        'panch saya': 500,
        'ek hajar': 1000,
        '५००': 500,
        'अढाई हजार': 2500,
      };
      for (final category in categories.entries) {
        for (final amount in amounts.entries) {
          final input = '${category.key} ${amount.key}';
          final parsed = parser.parse(input).single;
          expect(parsed.amount.minor, amount.value * 100, reason: input);
          expect(parsed.category.name, category.value, reason: input);
        }
      }
    },
  );

  test('a different account cannot claim a signed-out ledger', () async {
    final store = MemorySettingsStore();
    final session = SyncSession(store);
    await session.logIn(token: 'a', username: 'first', accountId: 1);
    await session.logOut();
    final reopened = SyncSession(store);
    await expectLater(
      reopened.logIn(token: 'b', username: 'second', accountId: 2),
      throwsA(isA<NetworkException>()),
    );
    expect(reopened.token, isNull);
    await reopened.logIn(token: 'a2', username: 'first', accountId: 1);
    expect(reopened.token, 'a2');
  });

  test(
    'weekly report separates advances, shares, dates and currencies',
    () async {
      final helper = newTestDatabase();
      addTearDown(helper.close);
      final repos = AppRepositories.sqlite(helper);
      final reports = LedgerReports(helper);
      final contact = await repos.people.add(name: 'Aarav');
      final monday = DateTime(2026, 11, 30);
      for (final paid in [true, false]) {
        await repos.expenses.add(
          ExpenseDraft(
            amount: const Money(40000),
            categoryId: 1,
            dateTime: monday,
            paidByPersonId: paid ? null : contact.id,
            shares: {contact.id!: paid ? 20000 : 10000},
          ),
        );
      }
      for (final offset in [-1, 7]) {
        await repos.expenses.add(
          ExpenseDraft(
            amount: const Money(100),
            categoryId: 1,
            dateTime: DateTime(2026, 11, 30 + offset),
          ),
        );
      }
      final result = await reports.week(monday, 'NPR');
      expect(result.paid, 40000);
      expect(result.mine, 30000);
      expect(result.balances.single['net'], 10000);
      expect((await reports.week(monday, 'EUR')).mine, 0);
      expect(await reports.expensesCsv(), contains('Aarav'));
    },
  );

  test('trip reconciliation, portable restore, invalid file rollback and overwrite refusal', () async {
    final helper = newTestDatabase();
    addTearDown(helper.close);
    final repos = AppRepositories.sqlite(helper);
    final reports = LedgerReports(helper);
    await reports.saveTrip('Langtang', Money.fromMajor(30000));
    for (final amount in [28400, 2100]) {
      final expense = await repos.expenses.add(
        ExpenseDraft(
          amount: Money.fromMajor(amount),
          dateTime: testNow,
          categoryId: 1,
          description: '=bad,"formula"',
          photoPath: '/private/pic.jpg',
        ),
      );
      await reports.assign(1, expense.id!, amount == 2100);
    }
    final trip = TripReport(
      (await reports.trips()).single,
      await reports.entries('NPR', trip: 1),
    );
    expect(trip.remaining, 160000);
    expect(trip.net, 50000);
    expect(trip.statement(), contains('receipt-1.jpg'));
    expect(trip.statement(), contains("'=bad"));
    final backup = await reports.backup('NPR');
    expect(backup, isNot(contains('/private')));
    await helper.close();
    final dest = newTestDatabase();
    addTearDown(dest.close);
    final restore = LedgerReports(dest);
    final broken = jsonDecode(backup) as LedgerRow;
    broken['trip_item'] = [
      {'bogus': 'bad'},
    ];
    await expectLater(
      restore.restore(jsonEncode(broken)),
      throwsFormatException,
    );
    expect(await restore.trips(), isEmpty);
    expect(await restore.restore(backup), 'NPR');
    expect((await restore.entries('NPR', trip: 1)), hasLength(2));
    await expectLater(restore.restore(backup), throwsStateError);
    await restore.assign(1, 1, null);
    expect(await restore.entries('NPR'), hasLength(1));
  });
}
