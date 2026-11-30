import 'package:material_ui/material_ui.dart';

import '../widgets/empty_state.dart';

/// Shown when the app is asked to open a route name that does not exist.
class NotFoundScreen extends StatelessWidget {
  /// Creates the screen; [routeName] is the name that was not found.
  const NotFoundScreen({required this.routeName, super.key});

  /// The unknown route name (may be null).
  final String? routeName;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Page not found')),
      body: EmptyState(
        icon: Icons.explore_off_outlined,
        title: 'Page not found',
        message: 'There is no page called "${routeName ?? '(none)'}".',
      ),
    );
  }
}
