import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voiceledger/data/app_repositories.dart';
import 'package:voiceledger/models/expense_draft.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/models/person.dart';
import 'package:voiceledger/screens/expense_detail/expense_detail_screen.dart';

import '../fakes/fake_repositories.dart';
import '../fakes/fake_share_service.dart';
import '../helpers/test_app.dart';

/// History, expense details and the Categories grid.
void main() {
  final DateTime now = DateTime(2026, 11, 30, 18);

  /// Three expenses on two days; lunch is split with Aarav.
  Future<AppRepositories> seeded() async {
    final AppRepositories repos = fakeRepositories(clock: () => now);
    final Person aarav = await repos.people.add(name: 'Aarav');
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
        amount: const Money(30000),
        categoryId: 3,
        dateTime: DateTime(2026, 11, 29, 21),
        description: 'taxi home',
      ),
    );
    await repos.expenses.add(
      ExpenseDraft(
        amount: const Money(120000),
        categoryId: 2,
        dateTime: DateTime(2026, 11, 29, 10),
        description: 'groceries',
      ),
    );
    return repos;
  }

  Future<void> openHistory(
    WidgetTester tester, {
    Size size = const Size(400, 900),
    FakeShareService? share,
  }) async {
    useScreen(tester, size);
    await pumpApp(tester, repositories: await seeded(), share: share, now: now);
    await tester.tap(find.text('History').last);
    await tester.pumpAndSettle();
  }

  testWidgets('grouped by day with day totals', (WidgetTester tester) async {
    await openHistory(tester);
    expect(find.text('Today'), findsOneWidget);
    expect(find.text('Yesterday'), findsOneWidget);
    expect(find.text('Rs 1,500'), findsOneWidget); // yesterday's total
    expect(find.text('Taxi home'), findsOneWidget);
  });

  testWidgets('search and category chips filter the list', (
    WidgetTester tester,
  ) async {
    await openHistory(tester);
    await tester.enterText(find.byType(SearchBar), 'taxi');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    expect(find.text('Taxi home'), findsOneWidget);
    // (The word "Groceries" is still on screen as a chip, so look at rows.)
    expect(find.widgetWithText(ListTile, 'Groceries'), findsNothing);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Groceries'));
    await tester.pumpAndSettle();
    expect(find.text('Taxi home'), findsNothing);
    expect(find.widgetWithText(ListTile, 'Groceries'), findsOneWidget);
  });

  testWidgets('long-press → Share sends a summary through ShareService', (
    WidgetTester tester,
  ) async {
    final FakeShareService share = FakeShareService();
    await openHistory(tester, share: share);
    await tester.longPress(find.text('Taxi home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Share'));
    await tester.pumpAndSettle();
    expect(share.shared.single, startsWith('Rs 300 · Taxi home · Transport'));
  });

  testWidgets('long-press → Delete → confirm → Undo', (
    WidgetTester tester,
  ) async {
    await openHistory(tester);
    await tester.longPress(find.text('Taxi home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Taxi home'), findsNothing);

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(find.text('Taxi home'), findsOneWidget);
  });

  testWidgets('phone: tap opens the detail screen with a Hero and splits', (
    WidgetTester tester,
  ) async {
    await openHistory(tester);
    await tester.tap(find.text('Lunch and coffee'));
    await tester.pump(); // start the route + hero flight
    expect(find.byType(Hero), findsWidgets);
    await tester.pumpAndSettle();

    expect(find.byType(ExpenseDetailScreen), findsOneWidget);
    expect(find.text('Rs 850'), findsOneWidget);
    expect(find.text('Aarav'), findsOneWidget);
    expect(find.text('Owes you'), findsOneWidget);
    expect(find.text('Rs 425'), findsOneWidget);
    expect(find.text('Paid by you'), findsOneWidget);
  });

  testWidgets('tablet: master–detail, tapping does not navigate', (
    WidgetTester tester,
  ) async {
    await openHistory(tester, size: const Size(1280, 800));
    expect(find.text('Select an expense'), findsOneWidget);

    await tester.tap(find.text('Taxi home'));
    await tester.pumpAndSettle();
    expect(find.byType(ExpenseDetailScreen), findsNothing); // no new route
    expect(find.byType(ExpenseDetailView), findsOneWidget);
    expect(find.text('Rs 300'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  group('Categories grid', () {
    testWidgets('tiles show month totals; tap opens filtered History', (
      WidgetTester tester,
    ) async {
      useScreen(tester, const Size(400, 900));
      await pumpApp(tester, repositories: await seeded(), now: now);
      await tester.tap(find.text('Categories').last);
      await tester.pumpAndSettle();

      expect(find.text('November 2026'), findsOneWidget);
      expect(find.text('Rs 2,350 spent'), findsOneWidget);
      expect(find.text('Rs 1,200'), findsOneWidget); // Groceries tile

      await tester.tap(find.text('Groceries'));
      await tester.pumpAndSettle();
      expect(find.text('Groceries history'), findsOneWidget);
      expect(find.text('Taxi home'), findsNothing);
    });

    testWidgets('previous month has no spending; next is disabled now', (
      WidgetTester tester,
    ) async {
      useScreen(tester, const Size(400, 900));
      await pumpApp(tester, repositories: await seeded(), now: now);
      await tester.tap(find.text('Categories').last);
      await tester.pumpAndSettle();

      final IconButton next = tester.widget(
        find.widgetWithIcon(IconButton, Icons.chevron_right),
      );
      expect(next.onPressed, isNull);

      await tester.tap(find.byTooltip('Previous month'));
      await tester.pumpAndSettle();
      expect(find.text('October 2026'), findsOneWidget);
      expect(find.text('Rs 0 spent'), findsOneWidget);
    });

    testWidgets('tablet shows more columns', (WidgetTester tester) async {
      useScreen(tester, const Size(1280, 800));
      await pumpApp(tester, repositories: await seeded(), now: now);
      await tester.tap(find.text('Categories').last);
      await tester.pumpAndSettle();
      final double tileWidth = tester.getSize(find.byType(Card).first).width;
      expect(tileWidth, lessThanOrEqualTo(200));
      expect(tester.takeException(), isNull);
    });
  });
}
