import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

import 'data/app_repositories.dart';
import 'providers/budget_provider.dart';
import 'providers/category_provider.dart';
import 'providers/expense_provider.dart';
import 'routes.dart';
import 'theme/app_theme.dart';
import 'utils/clock.dart';

/// The root widget of VoiceLedger.
///
/// It puts the app's *state* (providers) above [MaterialApp], so every
/// screen – on any route – can read it with `context.watch<T>()` or
/// `context.read<T>()`.
class VoiceLedgerApp extends StatelessWidget {
  /// Creates the root widget with the [repositories] to use (SQLite in
  /// the real app, fakes in widget tests) and a [clock].
  const VoiceLedgerApp({
    required this.repositories,
    this.clock = systemClock,
    super.key,
  });

  /// Where data is stored.
  final AppRepositories repositories;

  /// "Now" for every calculation (fixed in tests).
  final Clock clock;

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: <SingleChildWidget>[
        // `..load()` is the cascade operator: create the object, call
        // load() on it, and still return the object itself.
        ChangeNotifierProvider<CategoryProvider>(
          create: (_) => CategoryProvider(repositories.categories)..load(),
        ),
        ChangeNotifierProvider<ExpenseProvider>(
          create: (_) => ExpenseProvider(
            expenses: repositories.expenses,
            people: repositories.people,
            clock: clock,
          )..load(),
        ),
        // BudgetProvider depends on ExpenseProvider's totals: every time
        // ExpenseProvider notifies, `update` passes the new totals on.
        ChangeNotifierProxyProvider<ExpenseProvider, BudgetProvider>(
          create: (_) => BudgetProvider(repositories.budgets, clock: clock)
            ..load(),
          update: (_, ExpenseProvider expenses, BudgetProvider? budget) =>
              budget!..updateSpending(
                month: expenses.monthSpent,
                today: expenses.todaySpent,
              ),
        ),
      ],
      child: MaterialApp(
        title: 'VoiceLedger',
        debugShowCheckedModeBanner: false,
        // Light and dark themes; ThemeMode.system follows the phone setting.
        // (A theme switch in Settings arrives in Phase 5.)
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: ThemeMode.system,
        // Named-route navigation: every screen has a name in routes.dart and
        // AppRouter turns a name (+ arguments) into a page.
        initialRoute: Routes.home,
        onGenerateRoute: AppRouter.onGenerateRoute,
      ),
    );
  }
}
