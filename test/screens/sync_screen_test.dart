import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voiceledger/data/app_repositories.dart';
import 'package:voiceledger/models/expense.dart';
import 'package:voiceledger/models/expense_draft.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/models/person.dart';
import 'package:voiceledger/providers/settings_provider.dart';
import 'package:voiceledger/providers/sync_provider.dart';
import 'package:voiceledger/screens/sync/sync_screen.dart';
import 'package:voiceledger/services/sync_session.dart';

import '../fakes/fake_api_server.dart';
import '../fakes/fake_repositories.dart';
import '../fakes/fake_services.dart';
import '../fakes/memory_settings_store.dart';
import '../helpers/test_app.dart';
import '../helpers/test_database.dart';

/// Account & sync screen: login/register forms, FutureBuilder states,
/// logout, and read-only shared expenses.
void main() {
  late FakeApiServer api;
  late FakeServices services;

  setUp(() {
    api = FakeApiServer();
    services = FakeServices(server: api.handle);
  });

  Map<String, Object?> sharedLunch() => <String, Object?>{
    'id': 7,
    'owner': 'aarav',
    'expense_uuid': 'e',
    'amount_minor': 85000,
    'currency': 'NPR',
    'description': 'lunch and coffee',
    'category': 'Food',
    'date_time': '2026-11-30T07:15:00Z',
    'deleted': false,
    'share_minor': 42500,
    'settled': false,
    'modified': '2026-11-30T07:16:00Z',
  };

  Future<void> openSync(
    WidgetTester tester, {
    SettingsProvider? settings,
    bool loggedIn = false,
  }) async {
    useScreen(tester, const Size(420, 1000));
    await pumpApp(tester, services: services, settings: settings);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    if (!loggedIn) {
      expect(find.text('Not signed in · works offline'), findsOneWidget);
    }
    await tester.tap(find.text('Account & sync'));
    await tester.pumpAndSettle();
  }

  Finder field(String label) => find.widgetWithText(TextFormField, label);

  testWidgets('login form validates before calling the server', (
    WidgetTester tester,
  ) async {
    await openSync(tester);
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    expect(find.text('Required'), findsNWidgets(2));
    expect(api.calls, isEmpty);
  });

  testWidgets('wrong password shows the server\'s message', (
    WidgetTester tester,
  ) async {
    await openSync(tester);
    await tester.enterText(field('Username or e-mail'), 'suwas');
    await tester.enterText(field('Password'), 'nope');
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();
    expect(find.text('Wrong username/e-mail or password.'), findsOneWidget);
  });

  testWidgets('log in → sync → shared list (FutureBuilder) → log out', (
    WidgetTester tester,
  ) async {
    api.shared.add(sharedLunch());
    await openSync(tester);
    await tester.enterText(field('Username or e-mail'), 'suwas');
    await tester.enterText(field('Password'), api.password);
    await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
    await tester.pumpAndSettle();

    // Logged in, synced at once, and the live list loaded.
    expect(find.text('suwas'), findsOneWidget);
    expect(find.textContaining('Last synced'), findsOneWidget);
    expect(
      api.calls,
      containsAll(<String>['POST /api/login', 'GET /api/splits']),
    );
    expect(find.text('lunch and coffee'), findsOneWidget);
    expect(find.text('Rs 425'), findsOneWidget);
    expect(find.text('you owe'), findsOneWidget);

    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
  });

  testWidgets('register shows field errors from the API', (
    WidgetTester tester,
  ) async {
    await openSync(tester);
    await tester.tap(find.text('Register'));
    await tester.pumpAndSettle();
    await tester.enterText(field('Username'), 'suwas');
    await tester.enterText(field('E-mail'), 'not-an-email');
    await tester.enterText(field('Password'), 'short');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid e-mail'), findsOneWidget);
    expect(find.text('At least 8 characters'), findsOneWidget);

    await tester.enterText(field('E-mail'), 'suwas@example.com');
    await tester.enterText(field('Password'), 'Str0ng-pass-123');
    await tester.tap(find.widgetWithText(FilledButton, 'Create account'));
    await tester.pumpAndSettle();
    expect(find.text('username: This username is taken.'), findsOneWidget);
  });

  testWidgets('offline: sync error and Retry on the shared list', (
    WidgetTester tester,
  ) async {
    // Already logged in from an earlier session, but the server is down.
    final MemorySettingsStore store = MemorySettingsStore();
    await SyncSession(store)
        .logIn(token: FakeApiServer.token, username: 'suwas');
    api.offline = true;
    await openSync(tester, settings: SettingsProvider(store), loggedIn: true);

    expect(find.textContaining('Cannot reach the server'), findsNWidgets(2));
    expect(find.text('Retry'), findsOneWidget);

    api
      ..offline = false
      ..shared.add(sharedLunch());
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect(find.text('lunch and coffee'), findsOneWidget);
  });

  testWidgets('shared expenses are read-only in the details', (
    WidgetTester tester,
  ) async {
    useScreen(tester, const Size(420, 1000));
    final AppRepositories repos = fakeRepositories(clock: () => testNow);
    final Person aarav = await repos.people.add(name: 'aarav');
    final Expense mine = await repos.expenses.add(
      ExpenseDraft(
        amount: const Money(42500),
        categoryId: 1,
        dateTime: testNow,
        description: 'lunch and coffee',
        paidByPersonId: aarav.id,
        shares: <int, int>{aarav.id!: 42500},
      ),
    );
    // Pretend sync stored it as shared by aarav.
    await repos.expenses.update(
      Expense(
        id: mine.id,
        uuid: mine.uuid,
        amount: mine.amount,
        categoryId: 1,
        dateTime: mine.dateTime,
        createdAt: mine.createdAt,
        updatedAt: mine.updatedAt,
        description: mine.description,
        paidByPersonId: aarav.id,
        sharedFrom: 'aarav',
      ),
    );
    await pumpApp(tester, repositories: repos, services: services);
    expect(find.textContaining('shared by aarav'), findsOneWidget);

    // Home opens the editor on tap – refused for a shared expense.
    await tester.tap(find.text('Lunch and coffee'));
    await tester.pumpAndSettle();
    expect(
      find.text('Shared by aarav – only they can change it.'),
      findsOneWidget,
    );
    expect(find.text('Edit expense'), findsNothing);

    // History opens the details: a "Shared by" chip and no Edit button.
    await tester.tap(find.text('History').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lunch and coffee'));
    await tester.pumpAndSettle();
    expect(find.text('Shared by aarav'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Edit'), findsNothing);
  });

  test('SyncProvider: a revoked token logs out', () async {
    final MemorySettingsStore store = MemorySettingsStore();
    final SyncSession session = SyncSession(store);
    await session.logIn(token: 'old-token', username: 'suwas');
    final SyncProvider sync = SyncProvider(
      session: session,
      client: FakeServices(server: api.handle).app.httpClient,
      repositories: fakeRepositories(),
      autoSync: false,
    );
    expect(await sync.syncNow(), isNull);
    expect(sync.isLoggedIn, isFalse);
    expect(sync.lastError, contains('log in again'));
  });

  test('SyncScreen and AccountForm are const-constructible', () {
    expect(const SyncScreen(), isA<StatelessWidget>());
    expect(const AccountForm(), isA<StatefulWidget>());
  });
}
