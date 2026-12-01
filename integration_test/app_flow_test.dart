import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:voiceledger/app.dart';
import 'package:voiceledger/data/app_repositories.dart';
import 'package:voiceledger/data/database_helper.dart';
import 'package:voiceledger/models/expense.dart';
import 'package:voiceledger/models/expense_draft.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/models/person.dart';
import 'package:voiceledger/providers/settings_provider.dart';
import 'package:voiceledger/services/app_services.dart';
import 'package:voiceledger/services/home_widget_service.dart';
import 'package:voiceledger/services/launch_actions.dart';
import 'package:voiceledger/services/map_service.dart';

import '../test/fakes/memory_settings_store.dart';

/// End-to-end tests that run the **whole app on a phone or emulator**:
/// real SQLite, real Kotlin platform channels, real navigation.
///
/// ```
/// flutter test integration_test/app_flow_test.dart -d emulator-5554
/// ```
///
/// They use their own database file, never the app's real data.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late String path;
  late DatabaseHelper db;

  setUp(() async {
    path = p.join(await getDatabasesPath(), 'integration_app.db');
    await deleteDatabase(path);
    db = DatabaseHelper(path: path);
  });

  tearDown(() async {
    await db.close();
    await deleteDatabase(path);
  });

  /// Starts the real app on the test database.
  Future<AppRepositories> startApp(WidgetTester tester) async {
    final AppRepositories repos = AppRepositories.sqlite(db);
    await tester.pumpWidget(
      VoiceLedgerApp(
        repositories: repos,
        services: AppServices.platform(),
        settings: SettingsProvider(MemorySettingsStore()),
      ),
    );
    await tester.pumpAndSettle();
    return repos;
  }

  /// Pumps until [finder] shows something (real database calls take real
  /// time on a device), failing after [timeout].
  Future<void> waitFor(
    WidgetTester tester,
    Finder finder, {
    Duration timeout = const Duration(seconds: 10),
  }) async {
    final DateTime end = DateTime.now().add(timeout);
    while (finder.evaluate().isEmpty) {
      if (DateTime.now().isAfter(end)) {
        fail('Timed out waiting for $finder');
      }
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('add with the form → History → delete → Undo', (
    WidgetTester tester,
  ) async {
    final AppRepositories repos = await startApp(tester);

    // 1. Add an expense with the form (anonymous route + result).
    await tester.tap(find.byTooltip('Add expense with the form'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), '850');
    await tester.enterText(find.byType(TextFormField).at(1), 'lunch and coffee');
    await tester.tap(find.byType(DropdownButtonFormField<int>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Food').last);
    await tester.pumpAndSettle();
    // On a real device the keyboard is open and would cover the bottom
    // bar later: close it, as a user would.
    FocusManager.instance.primaryFocus?.unfocus();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save expense'));
    await waitFor(tester, find.text('Saved Rs 850'));

    // Saved in SQLite, and queued for sync in the same transaction.
    final List<Expense> saved = await repos.expenses.list();
    expect(saved.single.amount, const Money(85000));
    expect(await repos.sync.pendingCount(), 1);

    // 2. It appears in History.
    await tester.tap(find.text('History').last);
    await tester.pumpAndSettle();
    await waitFor(tester, find.text('Lunch and coffee'));

    // 3. Long-press → Delete → confirm.
    await tester.longPress(find.text('Lunch and coffee'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete').last);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Delete'));
    await waitFor(tester, find.text('Undo'));
    await tester.pumpAndSettle(); // let the SnackBar finish sliding in
    expect(find.text('Lunch and coffee'), findsNothing);
    expect(await repos.expenses.list(), isEmpty); // soft-deleted

    // 4. Undo brings it back.
    await tester.tap(find.text('Undo'));
    await waitFor(tester, find.text('Lunch and coffee'));
    expect((await repos.expenses.list()).single.deleted, isFalse);
  });

  testWidgets('a split saved in SQLite shows as "owes you" on People', (
    WidgetTester tester,
  ) async {
    final AppRepositories repos = AppRepositories.sqlite(db);
    // What the voice flow saves for "Paid 850 for lunch, split with Aarav".
    final Person aarav = await repos.people.findOrCreate('Aarav');
    await repos.expenses.add(
      ExpenseDraft(
        amount: const Money(85000),
        categoryId: 1,
        dateTime: DateTime.now(),
        description: 'lunch',
        shares: <int, int>{aarav.id!: 42500},
      ),
    );

    await startApp(tester);
    await tester.tap(find.text('People').last);
    await tester.pumpAndSettle();
    await waitFor(tester, find.text('Aarav'));
    expect(find.textContaining('425'), findsWidgets);
    expect(find.textContaining('owes you'), findsWidgets);
  });

  testWidgets('data survives closing and reopening the app', (
    WidgetTester tester,
  ) async {
    AppRepositories repos = AppRepositories.sqlite(db);
    await repos.expenses.add(
      ExpenseDraft(
        amount: const Money(30000),
        categoryId: 3,
        dateTime: DateTime.now(),
        description: 'taxi',
      ),
    );
    await db.close(); // "close the app"

    db = DatabaseHelper(path: path); // "open it again"
    repos = await startApp(tester);
    await waitFor(tester, find.text('Taxi'));
    expect((await repos.expenses.list()).single.description, 'taxi');
  });

  testWidgets('the Kotlin platform channels answer on the device', (
    WidgetTester _,
  ) async {
    // No Maps key in a test build → the offline map is used.
    expect(await const PlatformMapService().hasGoogleMapsKey(), isFalse);
    // The widget channel saves data and counts widgets (none in tests).
    await const PlatformHomeWidgetService().update(
      HomeWidgetData.from(null, now: DateTime.now()),
    );
    expect(await const PlatformHomeWidgetService().count(), isA<int>());
    // Started by the test runner, not by a notification or the widget.
    expect(await PlatformLaunchActions().initialAction(), isNull);
  });
}
