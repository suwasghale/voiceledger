import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/data/data_exceptions.dart';
import 'package:voiceledger/models/expense.dart';
import 'package:voiceledger/models/expense_draft.dart';
import 'package:voiceledger/models/expense_split.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/models/person.dart';
import 'package:voiceledger/models/person_summary.dart';
import 'package:voiceledger/providers/people_provider.dart';
import 'package:voiceledger/utils/settle_up.dart';

import '../fakes/fake_expense_repository.dart';
import '../fakes/fake_repositories.dart';

/// Aarav owes me 425 (lunch) + 200 (taxi, settled); I owe Sita 300.
void main() {
  late FakeExpenseRepository expenses;
  late FakePersonRepository people;
  late PeopleProvider provider;
  late Person aarav;
  late Person sita;
  late Expense lunch;

  setUp(() async {
    expenses = FakeExpenseRepository();
    people = FakePersonRepository(hasSplits: expenses.personHasSplits);
    aarav = await people.add(name: 'Aarav');
    sita = await people.add(name: 'Sita');
    await people.add(name: 'Ram'); // shares nothing

    lunch = await expenses.add(
      ExpenseDraft(
        amount: const Money(85000),
        categoryId: 1,
        dateTime: DateTime(2026, 11, 30, 13),
        description: 'lunch and coffee',
        shares: <int, int>{aarav.id!: 42500},
      ),
    );
    final Expense taxi = await expenses.add(
      ExpenseDraft(
        amount: const Money(40000),
        categoryId: 3,
        dateTime: DateTime(2026, 11, 29),
        description: 'taxi',
        shares: <int, int>{aarav.id!: 20000},
      ),
    );
    await expenses.setSettled(
      expenseId: taxi.id!,
      personId: aarav.id!,
      settled: true,
    );
    await expenses.add(
      ExpenseDraft(
        amount: const Money(60000),
        categoryId: 1,
        dateTime: DateTime(2026, 11, 28),
        description: 'dinner',
        paidByPersonId: sita.id,
        shares: <int, int>{sita.id!: 30000},
      ),
    );

    provider = PeopleProvider(people: people, expenses: expenses);
    await provider.load();
  });

  test('balances: Aarav owes me 425, I owe Sita 300, Ram is settled', () {
    final PersonSummary a = provider.byId(aarav.id!)!;
    final PersonSummary s = provider.byId(sita.id!)!;
    expect(a.balance, const Money(42500)); // settled taxi not counted
    expect(a.items, hasLength(2));
    expect(a.openItems, hasLength(1));
    expect(s.balance, const Money(-30000));
    expect(provider.owedToMe, const Money(42500));
    expect(provider.iOwe, const Money(30000));
    String f(Money m) => '${m.minor ~/ 100}';
    expect(a.describe(f), 'Aarav owes you 425');
    expect(s.describe(f), 'You owe Sita 300');
  });

  test('sorted by size of the debt, settled people last', () {
    expect(
      provider.summaries.map((PersonSummary s) => s.person.name),
      <String>['Aarav', 'Sita', 'Ram'],
    );
    expect(provider.summaries.last.isSettled, isTrue);
  });

  test('other currencies are left out of the balances', () async {
    provider.update(revision: 1, currency: 'USD');
    await Future<void>.delayed(Duration.zero);
    expect(provider.byId(aarav.id!)!.balance, const Money.zero(currency: 'USD'));
  });

  test('settled shares drop out after a reload', () async {
    final ExpenseSplit split = (await expenses.splitsFor(lunch.id!)).single;
    await expenses.setSettled(
      expenseId: split.expenseId,
      personId: split.personId,
      settled: true,
    );
    provider.update(revision: 9, currency: 'NPR');
    await Future<void>.delayed(Duration.zero);
    expect(provider.byId(aarav.id!)!.isSettled, isTrue);
  });

  test('add a person; deleting someone with splits is refused', () async {
    final Person maya = await provider.addPerson(name: 'Maya', email: 'm@x.io');
    expect(provider.byId(maya.id!), isNotNull);
    await provider.deletePerson(maya.id!);
    expect(provider.byId(maya.id!), isNull);

    await expectLater(
      provider.deletePerson(aarav.id!),
      throwsA(isA<PersonHasSplitsException>()),
    );
  });

  group('SettleUp.message', () {
    test('they owe me: lists only what they owe, with dates', () {
      expect(
        SettleUp.message(provider.byId(aarav.id!)!),
        'Hi Aarav! Quick reminder from VoiceLedger: you owe me Rs 425.\n'
        '• Lunch and coffee – Rs 425 (30 Nov)\n'
        'Thanks!',
      );
    });

    test('I owe them', () {
      expect(
        SettleUp.message(provider.byId(sita.id!)!),
        'Hi Sita! I owe you Rs 300 – here is what for:\n'
        '• Dinner – Rs 300 (28 Nov)\n'
        'I will pay you back soon.',
      );
    });

    test('nothing to send when settled', () {
      final PersonSummary ram = provider.summaries.last;
      expect(SettleUp.message(ram), isNull);
    });
  });
}
