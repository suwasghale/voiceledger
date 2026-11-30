import 'package:material_ui/material_ui.dart';

import '../../widgets/empty_state.dart';

/// People tab: who owes whom after split expenses (Phase 7).
class PeopleScreen extends StatelessWidget {
  /// Creates the people tab.
  const PeopleScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return const EmptyState(
      icon: Icons.people_outline,
      title: 'No shared expenses yet',
      message: 'Say "split with Aarav" and VoiceLedger keeps track of '
          'who owes you.',
    );
  }
}
