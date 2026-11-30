import 'package:material_ui/material_ui.dart';

import 'routes.dart';
import 'theme/app_theme.dart';

/// The root widget of VoiceLedger.
///
/// It is a [StatelessWidget] because it has no data of its own that changes:
/// it only configures [MaterialApp] (themes, title and navigation).
class VoiceLedgerApp extends StatelessWidget {
  /// Creates the root widget.
  const VoiceLedgerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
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
    );
  }
}
