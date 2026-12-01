import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'data/app_repositories.dart';
import 'providers/budget_provider.dart';
import 'providers/category_provider.dart';
import 'providers/expense_provider.dart';
import 'providers/people_provider.dart';
import 'providers/settings_provider.dart';
import 'providers/sync_provider.dart';
import 'routes.dart';
import 'services/accelerometer_service.dart';
import 'services/app_services.dart';
import 'services/home_widget_service.dart';
import 'services/launch_actions.dart';
import 'services/location_service.dart';
import 'services/map_service.dart';
import 'services/photo_service.dart';
import 'services/reminder_service.dart';
import 'services/share_service.dart';
import 'services/speech_service.dart';
import 'services/sync_session.dart';
import 'theme/app_theme.dart';
import 'utils/clock.dart';

/// The root widget of VoiceLedger.
///
/// It puts the app's *state* (providers) above [MaterialApp], so every
/// screen – on any route – can read it with `context.watch<T>()` or
/// `context.read<T>()`.
///
/// Provider chain (arrows = "passes data to"):
/// `SettingsProvider → ExpenseProvider → BudgetProvider`
/// `SettingsProvider ──────────────────→ BudgetProvider`
class VoiceLedgerApp extends StatelessWidget {
  /// Creates the root widget with the [repositories] (SQLite in the real
  /// app, fakes in widget tests), the native [services], the saved
  /// [settings] and a [clock].
  const VoiceLedgerApp({
    required this.repositories,
    required this.services,
    required this.settings,
    this.clock = systemClock,
    super.key,
  });

  /// Where data is stored.
  final AppRepositories repositories;

  /// Everything that talks to Android (fakes in tests).
  final AppServices services;

  /// Saved settings (created in main() because reading them is async).
  final SettingsProvider settings;

  /// "Now" for every calculation (fixed in tests).
  final Clock clock;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: <SingleChildWidget>[
        // Plain (non-notifying) providers for objects that never change:
        // screens that need a repository or the share service read them.
        Provider<AppRepositories>.value(value: repositories),
        Provider<ShareService>.value(value: services.share),
        Provider<SpeechService>.value(value: services.speech),
        Provider<AccelerometerService>.value(value: services.accelerometer),
        Provider<LocationService>.value(value: services.location),
        Provider<ReminderService>.value(value: services.reminders),
        Provider<LaunchActions>.value(value: services.launch),
        Provider<PhotoService>.value(value: services.photos),
        Provider<MapService>.value(value: services.maps),
        Provider<HomeWidgetService>.value(value: services.homeWidget),
        // `.value` because the object was already created in main().
        ChangeNotifierProvider<SettingsProvider>.value(value: settings),
        // `..load()` is the cascade operator: create the object, call
        // load() on it, and still return the object itself.
        ChangeNotifierProvider<CategoryProvider>(
          create: (_) => CategoryProvider(repositories.categories)..load(),
        ),
        // ExpenseProvider needs the currency from Settings.
        ChangeNotifierProxyProvider<SettingsProvider, ExpenseProvider>(
          create: (_) => ExpenseProvider(
            expenses: repositories.expenses,
            people: repositories.people,
            clock: clock,
            currency: settings.currency,
          )..load(),
          update: (_, SettingsProvider s, ExpenseProvider? expenses) =>
              expenses!..updateCurrency(s.currency),
        ),
        // BudgetProvider needs Settings (currency, default budget) AND
        // the totals from ExpenseProvider: a ProxyProvider*2*.
        ChangeNotifierProxyProvider2<
          SettingsProvider,
          ExpenseProvider,
          BudgetProvider
        >(
          create: (_) =>
              BudgetProvider(repositories.budgets, clock: clock)..load(),
          update:
              (_, SettingsProvider s, ExpenseProvider e, BudgetProvider? b) =>
                  b!
                    ..updateSettings(
                      currency: s.currency,
                      defaultBudget: s.defaultBudget,
                    )
                    ..updateSpending(month: e.monthSpent, today: e.todaySpent),
        ),
        // People and balances: reloads when expenses or the currency change.
        ChangeNotifierProxyProvider2<
          SettingsProvider,
          ExpenseProvider,
          PeopleProvider
        >(
          create: (_) => PeopleProvider(
            people: repositories.people,
            expenses: repositories.expenses,
          ),
          update:
              (_, SettingsProvider s, ExpenseProvider e, PeopleProvider? p) =>
                  p!..update(revision: e.revision, currency: s.currency),
        ),
        // Account + sync with our API. After a sync brings new data,
        // ExpenseProvider reloads (and with it History, People, Map…);
        // after a local change, the "waiting to sync" count updates.
        ChangeNotifierProxyProvider<ExpenseProvider, SyncProvider>(
          create: (BuildContext context) => SyncProvider(
            session: SyncSession(settings.store),
            client: services.httpClient,
            repositories: repositories,
            onDataChanged: () =>
                unawaited(context.read<ExpenseProvider>().reloadAfterSync()),
          ),
          update: (_, ExpenseProvider e, SyncProvider? sync) =>
              sync!..localRevision(e.revision),
        ),
        // Home-screen widget: whenever the budget numbers change, send the
        // new "Safe to spend today" to Android. `lazy: false` creates it
        // at start-up even though no screen reads it.
        ProxyProvider<BudgetProvider, HomeWidgetUpdater>(
          lazy: false,
          create: (_) => HomeWidgetUpdater(services.homeWidget, clock: clock),
          update: (_, BudgetProvider budget, HomeWidgetUpdater? widget) {
            unawaited(widget!.budgetChanged(budget.safeToSpend));
            return widget;
          },
        ),
      ],
      // Builder gives us a context *below* the providers, so we can watch
      // the theme setting.
      child: Builder(
        builder: (BuildContext context) => MaterialApp(
          title: 'VoiceLedger',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.light(),
          darkTheme: AppTheme.dark(),
          // Light / dark / system, chosen in Settings.
          themeMode: context.watch<SettingsProvider>().themeMode,
          // Named-route navigation: every screen has a name in routes.dart
          // and AppRouter turns a name (+ arguments) into a page.
          initialRoute: Routes.home,
          onGenerateRoute: AppRouter.onGenerateRoute,
        ),
      ),
    );
  }
}
