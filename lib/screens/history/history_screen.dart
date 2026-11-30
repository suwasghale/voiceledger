import 'package:material_ui/material_ui.dart';

import '../../widgets/empty_state.dart';

/// History tab: every expense grouped by day (built in Phase 6).
class HistoryScreen extends StatelessWidget {
  /// Creates the history tab.
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.receipt_long_outlined,
      title: 'No history yet',
      message: 'Your expenses will appear here, grouped by day, '
          'with search and filters.',
    );
  }
}
