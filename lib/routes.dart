import 'package:material_ui/material_ui.dart';

import 'screens/not_found_screen.dart';
import 'screens/settings/settings_screen.dart';
import 'screens/shell/home_shell.dart';

/// All named routes of the app, in one place.
///
/// Using constants instead of typing '/settings' in many files means a typo
/// becomes a compile error instead of a "page not found" at runtime.
abstract final class Routes {
  /// The main screen with the five tabs.
  static const String home = '/';

  /// App settings.
  static const String settings = '/settings';
}

/// Turns a route name (plus optional arguments) into a page.
///
/// [MaterialApp.onGenerateRoute] calls this every time the app navigates
/// with `Navigator.pushNamed(context, Routes.something)`.
abstract final class AppRouter {
  /// Builds the [Route] for [settings.name]; unknown names show a
  /// [NotFoundScreen] instead of crashing.
  static Route<void> onGenerateRoute(RouteSettings settings) {
    // A Dart *switch expression*: picks the screen widget for the name.
    final Widget page = switch (settings.name) {
      Routes.home => const HomeShell(),
      Routes.settings => const SettingsScreen(),
      _ => NotFoundScreen(routeName: settings.name),
    };
    return MaterialPageRoute<void>(
      builder: (BuildContext context) => page,
      // Passing settings keeps the name/arguments available to the page.
      settings: settings,
    );
  }
}
