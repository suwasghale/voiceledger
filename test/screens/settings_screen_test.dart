import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voiceledger/data/app_repositories.dart';
import 'package:voiceledger/models/category.dart';
import 'package:voiceledger/models/expense_draft.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/providers/settings_provider.dart';

import '../fakes/fake_repositories.dart';
import '../fakes/memory_settings_store.dart';
import '../helpers/test_app.dart';

void main() {
  final DateTime now = DateTime(2026, 11, 15, 12);

  Future<SettingsProvider> openSettings(
    WidgetTester tester, {
    AppRepositories? repos,
  }) async {
    useScreen(tester, const Size(420, 1800));
    final SettingsProvider settings = SettingsProvider(MemorySettingsStore());
    await pumpApp(tester, repositories: repos, settings: settings, now: now);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    return settings;
  }

  testWidgets('theme switch recolours the whole app at once', (
    WidgetTester tester,
  ) async {
    final SettingsProvider s = await openSettings(tester);
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();

    expect(s.themeMode, ThemeMode.dark);
    final MaterialApp app = tester.widget(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
  });

  testWidgets('default budget is used on Home when the month has none', (
    WidgetTester tester,
  ) async {
    await openSettings(tester);
    await tester.tap(find.text('Default monthly budget'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField), '16000');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Rs 16,000 per month'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    // 16 days left on 15 Nov → Rs 1,000 a day.
    expect(find.text('Rs 1,000'), findsOneWidget);
    expect(find.text('Budget (default)'), findsOneWidget);
  });

  testWidgets('changing the currency changes formats and totals', (
    WidgetTester tester,
  ) async {
    final AppRepositories repos = fakeRepositories(clock: () => now);
    await repos.expenses.add(
      ExpenseDraft(amount: const Money(50000), categoryId: 1, dateTime: now),
    );
    await openSettings(tester, repos: repos);

    await tester.tap(find.text('Currency'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('USD'));
    await tester.pumpAndSettle();
    expect(find.textContaining(r'USD ($)'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    // The NPR expense is not added into the USD total.
    expect(find.text(r'$0'), findsWidgets);
  });

  testWidgets('switches and the reminder time are saved', (
    WidgetTester tester,
  ) async {
    final SettingsProvider s = await openSettings(tester);
    await tester.tap(find.text('Shake to log'));
    await tester.tap(find.text('Daily reminder'));
    await tester.pumpAndSettle();
    expect(s.shakeToLog, isTrue);
    expect(s.reminderEnabled, isTrue);

    await tester.tap(find.text('Reminder time'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    expect(s.reminderTime, const TimeOfDay(hour: 20, minute: 0));
  });

  testWidgets('keywords: edit a category and the parser uses it at once', (
    WidgetTester tester,
  ) async {
    final AppRepositories repos = fakeRepositories(clock: () => now);
    await openSettings(tester, repos: repos);
    await tester.tap(find.text('Category keywords'));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField).first, 'selroti 40');
    await tester.pump();
    expect(find.text('Category: Other'), findsOneWidget);

    await tester.tap(find.text('Food'));
    await tester.pumpAndSettle();
    final TextField field = tester.widget(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
    );
    await tester.enterText(
      find.byWidget(field),
      '${field.controller!.text}, selroti',
    );
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(find.text('Category: Food'), findsOneWidget);
    final Category food = (await repos.categories.getByName('Food'))!;
    expect(food.keywords, contains('selroti'));
  });

  testWidgets('Material vs Cupertino demo switches widget families', (
    WidgetTester tester,
  ) async {
    // The demo shows spinners that animate forever, so pumpAndSettle()
    // would never finish: we move time forward by fixed steps instead.
    Future<void> wait() => tester.pump(const Duration(milliseconds: 600));

    final SettingsProvider s = await openSettings(tester);
    await tester.tap(find.text('Material vs Cupertino demo'));
    await wait();
    await wait();

    expect(find.byType(Slider), findsOneWidget);
    expect(find.byType(CupertinoSlider), findsNothing);

    await tester.tap(find.text('Cupertino'));
    await wait(); // cross-fade runs…
    await wait(); // …and the old Material demo is removed
    expect(s.uiStyle, UiStyle.cupertino);
    expect(find.byType(CupertinoSlider), findsOneWidget);
    expect(find.byType(CupertinoSwitch), findsOneWidget);

    await tester.tap(find.text('Show dialog'));
    await wait();
    expect(find.byType(CupertinoAlertDialog), findsOneWidget);
    await tester.tap(find.text('OK'));
    await wait();

    // The demo maths: Rs 850 + 10% = 935, split in two = 467.50.
    expect(
      find.text('Total Rs 935.00 · you pay Rs 467.50'),
      findsOneWidget,
    );
  });
}
