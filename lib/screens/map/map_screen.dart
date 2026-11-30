import 'package:material_ui/material_ui.dart';

import '../../widgets/empty_state.dart';

/// Map tab: where you spent money, one marker per expense (Phase 10).
class MapScreen extends StatelessWidget {
  /// Creates the map tab.
  const MapScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.map_outlined,
      title: 'Spending map',
      message: 'Expenses saved with a location will appear here as '
          'coloured pins.',
    );
  }
}
