import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voiceledger/data/app_repositories.dart';
import 'package:voiceledger/models/expense_draft.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/models/person.dart';
import 'package:voiceledger/screens/people/person_detail_screen.dart';

import '../fakes/fake_repositories.dart';
import '../fakes/fake_share_service.dart';
import '../helpers/test_app.dart';

void main() {
  final DateTime now = DateTime(2026, 11, 30, 18);

  /// Aarav owes me 425 (lunch); I owe Sita 300 (dinner she paid).
  Future<AppRepositories> seeded() async {
    final AppRepositories repos = fakeRepositories(clock: () => now);
    final Person aarav = await repos.people.add(name: 'Aarav');
    final Person sita = await repos.people.add(name: 'Sita');
    await repos.expenses.add(
      ExpenseDraft(
        amount: const Money(85000),
        categoryId: 1,
        dateTime: DateTime(2026, 11, 30, 13),
        description: 'lunch and coffee',
        shares: <int, int>{aarav.id!: 42500},
      ),
    );
    await repos.expenses.add(
      ExpenseDraft(
        amount: const Money(60000),
        categoryId: 1,
        dateTime: DateTime(2026, 11, 28, 20),
        description: 'dinner',
        paidByPersonId: sita.id,
        shares: <int, int>{sita.id!: 30000},
      ),
    );
    return repos;
  }

  Future<void> openPeople(
    WidgetTester tester, {
    Size size = const Size(400, 900),
    FakeShareService? share,
  }) async {
    useScreen(tester, size);
    await pumpApp(tester, repositories: await seeded(), share: share, now: now);
    await tester.tap(find.text('People').last);
    await tester.pumpAndSettle();
  }

  testWidgets('list shows who owes whom and the totals', (
    WidgetTester tester,
  ) async {
    await openPeople(tester);
    expect(find.text('Aarav owes you Rs 425'), findsOneWidget);
    expect(find.text('You owe Sita Rs 300'), findsOneWidget);
    expect(find.text('Owed to you'), findsOneWidget);
    expect(find.text('Rs 425'), findsOneWidget);
    expect(find.text('Rs 300'), findsOneWidget);
  });

  testWidgets('Settle up shares a prefilled message', (
    WidgetTester tester,
  ) async {
    final FakeShareService share = FakeShareService();
    await openPeople(tester, share: share);
    await tester.tap(find.text('Aarav'));
    await tester.pumpAndSettle();
    expect(find.byType(PersonDetailScreen), findsOneWidget);

    await tester.tap(find.text('Settle up'));
    await tester.pumpAndSettle();
    expect(share.shared.single, contains('you owe me Rs 425'));
    expect(share.shared.single, contains('• Lunch and coffee – Rs 425 (30 Nov)'));
  });

  testWidgets('Mark as settled asks, settles, and Undo reverts', (
    WidgetTester tester,
  ) async {
    await openPeople(tester);
    await tester.tap(find.text('Aarav'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Mark as settled'));
    await tester.pumpAndSettle();
    expect(find.text('Settle up with Aarav?'), findsOneWidget);
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Mark as settled'),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('All settled'), findsOneWidget);
    expect(find.text('Settle up'), findsNothing);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Aarav owes you Rs 425'), findsOneWidget);
  });

  testWidgets('one check box settles a single expense', (
    WidgetTester tester,
  ) async {
    await openPeople(tester);
    await tester.tap(find.text('Sita'));
    await tester.pumpAndSettle();
    expect(find.text('You owe Sita Rs 300'), findsOneWidget);

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(find.text('All settled'), findsOneWidget);
  });

  testWidgets('add a person with the validated dialog', (
    WidgetTester tester,
  ) async {
    await openPeople(tester);
    await tester.tap(find.byTooltip('Add person'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Enter a name'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(0), 'Maya');
    await tester.enterText(find.byType(TextFormField).at(2), 'maya@');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('That does not look like an e-mail'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField).at(2), 'maya@example.com');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Maya'), findsOneWidget);
    expect(find.text('All settled'), findsOneWidget);
  });

  testWidgets('a new person can be deleted; one with splits has no Delete', (
    WidgetTester tester,
  ) async {
    await openPeople(tester);
    await tester.tap(find.text('Aarav'));
    await tester.pumpAndSettle();
    expect(find.text('Delete'), findsNothing);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Add person'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).first, 'Maya');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Maya'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Deleted Maya'), findsOneWidget);
    expect(find.text('Maya'), findsNothing);
  });

  testWidgets('tablet: master–detail without navigation', (
    WidgetTester tester,
  ) async {
    await openPeople(tester, size: const Size(1280, 800));
    expect(find.text('Select a person'), findsOneWidget);
    await tester.tap(find.text('Sita'));
    await tester.pumpAndSettle();
    expect(find.byType(PersonDetailScreen), findsNothing);
    expect(find.byType(PersonDetailView), findsOneWidget);
    expect(find.text('Shared expenses'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('from an expense\'s split row to the person page', (
    WidgetTester tester,
  ) async {
    useScreen(tester, const Size(400, 900));
    await pumpApp(tester, repositories: await seeded(), now: now);
    await tester.tap(find.text('History').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lunch and coffee'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Aarav'));
    await tester.pumpAndSettle();
    expect(find.byType(PersonDetailScreen), findsOneWidget);
    expect(find.text('Aarav owes you Rs 425'), findsOneWidget);
  });
}
