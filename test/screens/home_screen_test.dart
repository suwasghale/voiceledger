import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voiceledger/data/app_repositories.dart';
import 'package:voiceledger/models/expense_draft.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/screens/home/dashboard_header.dart';
import 'package:voiceledger/screens/home/home_screen.dart';
import 'package:voiceledger/widgets/safe_to_spend_ring.dart';

import '../fakes/fake_repositories.dart';
import '../helpers/test_app.dart';

/// The dashboard end to end with fake repositories:
/// 15 Nov 2026, budget Rs 30,000, Rs 14,000 spent earlier this month and
/// a Rs 300 lunch today → daily allowance Rs 1,000, safe today Rs 700.
void main() {
  final DateTime now = DateTime(2026, 11, 15, 12);

  Future<AppRepositories> seeded({bool withBudget = true}) async {
    final AppRepositories repos = fakeRepositories(clock: () => now);
    if (withBudget) {
      await repos.budgets.setForMonth(now, Money.fromMajor(30000));
    }
    await repos.expenses.add(
      ExpenseDraft(
        amount: Money.fromMajor(14000),
        categoryId: 4, // Rent
        dateTime: DateTime(2026, 11, 2),
        description: 'rent',
      ),
    );
    await repos.expenses.add(
      ExpenseDraft(
        amount: Money.fromMajor(300),
        categoryId: 1, // Food
        dateTime: DateTime(2026, 11, 15, 9, 30),
        description: 'lunch',
      ),
    );
    return repos;
  }

  testWidgets('shows safe-to-spend, totals and today\'s expense', (
    WidgetTester tester,
  ) async {
    useScreen(tester, const Size(390, 844));
    await pumpApp(tester, repositories: await seeded(), now: now);

    expect(find.text('Safe to spend today'), findsOneWidget);
    expect(find.text('Rs 700'), findsOneWidget);
    expect(find.text('of Rs 1,000 today'), findsOneWidget);
    expect(find.text('Rs 14.3K'), findsOneWidget); // this month (compact)
    expect(find.text('Lunch'), findsOneWidget); // today's list
    expect(find.text('Rent'), findsNothing); // not today
  });

  testWidgets('tapping the ring toggles between today and the month', (
    WidgetTester tester,
  ) async {
    useScreen(tester, const Size(390, 844));
    await pumpApp(tester, repositories: await seeded(), now: now);

    await tester.tap(find.byType(SafeToSpendRing));
    await tester.pumpAndSettle();
    expect(find.text('Left this month'), findsOneWidget);
    expect(find.text('Rs 15,700'), findsOneWidget);
    expect(find.text('16 days left'), findsOneWidget);
  });

  testWidgets('swipe to delete, then Undo brings it back', (
    WidgetTester tester,
  ) async {
    useScreen(tester, const Size(390, 844));
    await pumpApp(tester, repositories: await seeded(), now: now);

    await tester.drag(find.text('Lunch'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(find.text('Lunch'), findsNothing);
    expect(find.text('Deleted Rs 300'), findsOneWidget);
    expect(find.text('Rs 1,000'), findsOneWidget); // all of today is safe again

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Lunch'), findsOneWidget);
    expect(find.text('Rs 700'), findsOneWidget);
  });

  testWidgets('set a budget with the validated dialog', (
    WidgetTester tester,
  ) async {
    useScreen(tester, const Size(390, 844));
    await pumpApp(
      tester,
      repositories: await seeded(withBudget: false),
      now: now,
    );

    await tester.tap(find.text('Set budget'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Enter an amount'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), 'lots');
    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Numbers only, e.g. 30000'), findsOneWidget);

    await tester.enterText(find.byType(TextFormField), '30,000');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(find.text('Rs 700'), findsOneWidget);
  });

  testWidgets('typed capture: a sentence, preview, remove one, save', (
    WidgetTester tester,
  ) async {
    useScreen(tester, const Size(390, 844));
    await pumpApp(tester, repositories: await seeded(), now: now);

    await tester.tap(find.text('Speak'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Type instead'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField),
      'Spent 1200 on groceries and 300 on taxi',
    );
    await tester.pump();
    expect(find.text('Save 2 expenses'), findsOneWidget);

    // Remove the taxi card: the parent sheet updates its own list.
    await tester.tap(find.byTooltip('Remove').last);
    await tester.pump();
    expect(find.text('Save'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text('Taxi'), findsNothing);
    expect(find.text('Saved Rs 1,200'), findsOneWidget);
  });

  testWidgets('typed capture says so when no amount was found', (
    WidgetTester tester,
  ) async {
    useScreen(tester, const Size(390, 844));
    await pumpApp(tester, repositories: await seeded(), now: now);

    await tester.tap(find.text('Speak'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Type instead'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'lunch with friends');
    await tester.pump();
    expect(find.text('No amount found yet'), findsOneWidget);
    final FilledButton save = tester.widget(
      find.ancestor(of: find.text('Save'), matching: find.byType(FilledButton)),
    );
    expect(save.onPressed, isNull); // disabled
  });

  testWidgets('tablet: header on the left, list on the right', (
    WidgetTester tester,
  ) async {
    useScreen(tester, const Size(1280, 800));
    await pumpApp(tester, repositories: await seeded(), now: now);

    final Offset header = tester.getCenter(find.byType(DashboardHeader));
    final Offset list = tester.getCenter(find.byType(TodayExpenseList));
    expect(header.dx, lessThan(list.dx));
    expect(tester.takeException(), isNull);
  });

  testWidgets('phone landscape with data does not overflow', (
    WidgetTester tester,
  ) async {
    useScreen(tester, const Size(640, 360));
    await pumpApp(tester, repositories: await seeded(), now: now);
    expect(tester.takeException(), isNull);
  });
}
