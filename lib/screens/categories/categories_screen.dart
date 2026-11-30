import 'package:material_ui/material_ui.dart';

import '../../widgets/empty_state.dart';

/// Categories tab: a grid of category tiles with monthly totals (Phase 6).
class CategoriesScreen extends StatelessWidget {
  /// Creates the categories tab.
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.grid_view_rounded,
      title: 'Categories',
      message: 'Food, groceries, transport and more, '
          'each with its total for this month.',
    );
  }
}
