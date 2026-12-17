import 'package:material_ui/material_ui.dart';

import 'models/category.dart';
import 'models/expense.dart';
import 'screens/expense_detail/expense_detail_screen.dart';
import 'screens/expense_form/expense_form_screen.dart';
import 'screens/history/history_screen.dart';
import 'screens/not_found_screen.dart';
import 'screens/people/person_detail_screen.dart';
import 'screens/settings/keywords_screen.dart';
import 'screens/settings/settings_screen.dart';
import 'screens/shell/home_shell.dart';
import 'screens/style_demo/style_demo_screen.dart';
import 'screens/sync/sync_screen.dart';
import 'services/sync_session.dart';

/// All named routes of the app, in one place.
///
/// Using constants instead of typing '/settings' in many files means a typo
/// becomes a compile error instead of a "page not found" at runtime.
abstract final class Routes {
  /// The main screen with the five tabs.
  static const String home = '/';

  /// App settings.
  static const String settings = '/settings';

  /// Edit the voice keywords of each category.
  static const String keywords = '/settings/keywords';

  /// Material vs Cupertino demo.
  static const String styleDemo = '/style-demo';

  /// Edit an expense. **Argument:** the [Expense]. **Returns:** the saved
  /// expense (or the deleted one, marked `deleted`).
  static const String editExpense = '/expense/edit';

  /// Details of one expense. **Argument:** [ExpenseDetailArgs].
  static const String expenseDetail = '/expense/detail';

  /// History filtered to one category. **Argument:** the [Category].
  static const String history = '/history';

  /// One person's balance and shared expenses. **Argument:**
  /// [PersonDetailArgs].
  static const String personDetail = '/people/detail';

  /// Log in / register and sync with the API.
  static const String sync = '/sync';
}

/// Turns a route name (plus optional arguments) into a page.
///
/// [MaterialApp.onGenerateRoute] calls this every time the app navigates
/// with `Navigator.pushNamed(context, Routes.something, arguments: …)`.
abstract final class AppRouter {
  /// Builds the [Route] for [settings.name]; unknown names (or wrong
  /// arguments) show a [NotFoundScreen] instead of crashing.
  static Route<dynamic> onGenerateRoute(RouteSettings settings) {
    // A Dart *switch expression* with *patterns*: `final Expense e` both
    // checks that the argument is an Expense and gives it a name.
    return switch (settings.name) {
      Routes.home => _page<void>(const HomeShell(), settings),
      Routes.settings => _page<void>(const SettingsScreen(), settings),
      Routes.keywords => _page<void>(const KeywordsScreen(), settings),
      Routes.styleDemo => _page<void>(const StyleDemoScreen(), settings),
      Routes.sync when SyncSession.enabled => _page<void>(const SyncScreen(), settings),
      Routes.editExpense => switch (settings.arguments) {
        final Expense e => _page<Expense>(ExpenseFormScreen(initial: e), settings),
        _ => _page<Expense>(NotFoundScreen(routeName: settings.name), settings),
      },
      Routes.expenseDetail => switch (settings.arguments) {
        final ExpenseDetailArgs a => _page<void>(
          ExpenseDetailScreen(args: a),
          settings,
        ),
        _ => _notFound(settings),
      },
      Routes.history => switch (settings.arguments) {
        final Category c => _page<void>(HistoryScreen(category: c), settings),
        _ => _notFound(settings),
      },
      Routes.personDetail => switch (settings.arguments) {
        final PersonDetailArgs a => _page<void>(
          PersonDetailScreen(args: a),
          settings,
        ),
        _ => _notFound(settings),
      },
      _ => _notFound(settings),
    };
  }

  /// The route's type parameter is the type of its *result*. It must
  /// match the `pushNamed<T>` call, e.g. `pushNamed<Expense>` needs a
  /// `MaterialPageRoute<Expense>`.
  static MaterialPageRoute<T> _page<T>(Widget page, RouteSettings settings) =>
      MaterialPageRoute<T>(builder: (_) => page, settings: settings);

  static Route<dynamic> _notFound(RouteSettings settings) =>
      _page<void>(NotFoundScreen(routeName: settings.name), settings);
}
