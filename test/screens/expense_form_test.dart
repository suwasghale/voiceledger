import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voiceledger/data/app_repositories.dart';
import 'package:voiceledger/data/expense_query.dart';
import 'package:voiceledger/models/expense.dart';
import 'package:voiceledger/models/expense_draft.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/models/payment_method.dart';
import 'package:voiceledger/screens/expense_form/expense_form_screen.dart';

import '../fakes/fake_repositories.dart';
import '../helpers/test_app.dart';

/// The add/edit form: validation, every input type, navigation results.
void main() {
  final DateTime now = DateTime(2026, 11, 15, 12);

  group('validators (unit tests)', () {
    test('amount', () {
      expect(ExpenseFormScreen.validateAmount(''), 'Enter an amount');
      expect(
        ExpenseFormScreen.validateAmount('12a'),
        'Use digits, e.g. 850 or 850.50',
      );
      expect(
        ExpenseFormScreen.validateAmount('1.555'),
        'At most 2 decimal places',
      );
      expect(
        ExpenseFormScreen.validateAmount('0'),
        'The amount must be more than 0',
      );
      expect(
        ExpenseFormScreen.validateAmount('10000000'),
        'That amount is too large',
      );
      expect(ExpenseFormScreen.validateAmount('1,200.50'), isNull);
    });

    test('description', () {
      expect(ExpenseFormScreen.validateDescription('lunch'), isNull);
      expect(
        ExpenseFormScreen.validateDescription('x' * 81),
        'Keep it under 80 characters',
      );
    });
  });

  Future<AppRepositories> open(WidgetTester tester) async {
    useScreen(tester, const Size(400, 1000));
    final AppRepositories repos = await pumpApp(tester, now: now);
    await tester.tap(find.byTooltip('Add expense with the form'));
    await tester.pumpAndSettle();
    return repos;
  }

  testWidgets('empty form shows the validation messages', (
    WidgetTester tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();

    expect(find.text('Enter an amount'), findsOneWidget);
    expect(find.text('Choose a category'), findsOneWidget);
    expect(find.text('Add expense'), findsOneWidget); // still on the form
  });

  testWidgets('fill every field, save, and the result comes back (pop)', (
    WidgetTester tester,
  ) async {
    final AppRepositories repos = await open(tester);

    await tester.enterText(find.byType(TextFormField).at(0), '1,250.50');
    await tester.enterText(find.byType(TextFormField).at(1), 'Movie night');
    // Dropdown: open it, pick "Entertainment".
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Entertainment').last);
    await tester.pumpAndSettle();
    // Radio button and checkbox.
    await tester.tap(find.text('Card'));
    await tester.tap(find.text('Repeats every month'));
    await tester.pump();
    // Date picker: choose the 10th, then accept the time.
    await tester.tap(find.text('Date and time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('10'));
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK')); // time picker
    await tester.pumpAndSettle();

    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();

    // Back on Home, with the SnackBar built from the returned expense.
    expect(find.text('Saved Rs 1,250.50'), findsOneWidget);
    final Expense saved = (await repos.expenses.list()).single;
    expect(saved.amount, const Money(125050));
    expect(saved.description, 'Movie night');
    expect(saved.categoryId, 8); // Entertainment
    expect(saved.paymentMethod, PaymentMethod.card);
    expect(saved.isRecurring, isTrue);
    expect(saved.dateTime.day, 10);
  });

  testWidgets('going back with changes asks "Discard changes?"', (
    WidgetTester tester,
  ) async {
    await open(tester);
    await tester.enterText(find.byType(TextFormField).at(0), '99');
    await tester.pump(); // let the form rebuild PopScope (canPop: false)
    await tester.pageBack();
    await tester.pumpAndSettle();

    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Add expense'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Add expense'), findsNothing); // back on Home
  });

  group('edit (named route with arguments)', () {
    Future<AppRepositories> openEdit(WidgetTester tester) async {
      useScreen(tester, const Size(400, 1000));
      final AppRepositories repos = fakeRepositories(clock: () => now);
      await repos.expenses.add(
        ExpenseDraft(
          amount: const Money(85000),
          categoryId: 1,
          dateTime: DateTime(2026, 11, 15, 9),
          description: 'lunch',
          paymentMethod: PaymentMethod.wallet,
        ),
      );
      await pumpApp(tester, repositories: repos, now: now);
      await tester.tap(find.text('Lunch'));
      await tester.pumpAndSettle();
      return repos;
    }

    testWidgets('form is pre-filled and saving updates the expense', (
      WidgetTester tester,
    ) async {
      final AppRepositories repos = await openEdit(tester);
      expect(find.text('Edit expense'), findsOneWidget);
      expect(find.text('850'), findsOneWidget);
      expect(find.text('lunch'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(0), '900');
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();

      expect(find.text('Changes saved'), findsOneWidget);
      final Expense e = (await repos.expenses.list()).single;
      expect(e.amount, const Money(90000));
      expect(e.paymentMethod, PaymentMethod.wallet); // kept
    });

    testWidgets('delete asks first, returns to Home, and Undo restores', (
      WidgetTester tester,
    ) async {
      final AppRepositories repos = await openEdit(tester);
      await tester.tap(find.byTooltip('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this expense?'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();

      expect(find.text('Deleted Rs 850'), findsOneWidget);
      expect(await repos.expenses.list(), isEmpty);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(await repos.expenses.list(const ExpenseQuery()), hasLength(1));
      expect(find.text('Lunch'), findsOneWidget);
    });
  });

  testWidgets('tablet: the form keeps a readable width', (
    WidgetTester tester,
  ) async {
    useScreen(tester, const Size(1280, 800));
    await pumpApp(tester, now: now);
    await tester.tap(find.byTooltip('Add expense with the form'));
    await tester.pumpAndSettle();
    expect(tester.getSize(find.byType(Form)).width, lessThanOrEqualTo(600));
  });
}
