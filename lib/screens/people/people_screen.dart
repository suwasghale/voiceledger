import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/money.dart';
import '../../models/person_summary.dart';
import '../../providers/people_provider.dart';
import '../../routes.dart';
import '../../utils/money_format.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/person_dialog.dart';
import 'person_detail_screen.dart';

/// Opens the "Add person" dialog and saves the result.
Future<void> addPersonWithDialog(BuildContext context) async {
  final PeopleProvider people = context.read<PeopleProvider>();
  final PersonFormResult? r = await showPersonDialog(context);
  if (r == null) return;
  await people.addPerson(name: r.name, phone: r.phone, email: r.email);
}

/// People tab: who owes whom, with totals on top.
///
/// Wide layouts show the list and the selected person side by side
/// (master–detail), like History.
class PeopleScreen extends StatefulWidget {
  /// Creates the tab.
  const PeopleScreen({super.key});

  /// Body width from which list and details sit side by side.
  static const double twoPaneWidth = 700;

  @override
  State<PeopleScreen> createState() => _PeopleScreenState();
}

class _PeopleScreenState extends State<PeopleScreen> {
  int? _selectedId; // the person shown in the tablet detail pane

  @override
  Widget build(BuildContext context) {
    final PeopleProvider people = context.watch<PeopleProvider>();
    if (people.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (people.summaries.isEmpty) {
      return const EmptyState(
        icon: Icons.people_outline,
        title: 'No shared expenses yet',
        message: 'Say "split with Aarav" when you add an expense, '
            'or add someone with the + button.',
      );
    }

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool twoPane = constraints.maxWidth >= PeopleScreen.twoPaneWidth;
        final Widget list = _PeopleList(
          twoPane: twoPane,
          selectedId: _selectedId,
          onSelect: (int id) => setState(() => _selectedId = id),
        );
        if (!twoPane) return list;
        final int? selected = _selectedId;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(width: constraints.maxWidth * 0.42, child: list),
            const VerticalDivider(width: 1),
            Expanded(
              child: selected == null
                  ? const EmptyState(
                      icon: Icons.touch_app_outlined,
                      title: 'Select a person',
                      message: 'See what you share and settle up.',
                    )
                  : PersonDetailView(
                      key: ValueKey<int>(selected),
                      personId: selected,
                      onDeleted: () => setState(() => _selectedId = null),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _PeopleList extends StatelessWidget {
  const _PeopleList({
    required this.twoPane,
    required this.selectedId,
    required this.onSelect,
  });

  final bool twoPane;
  final int? selectedId;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final PeopleProvider people = context.watch<PeopleProvider>();
    final List<PersonSummary> list = people.summaries;
    return ListView.builder(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 24),
      itemCount: list.length + 1,
      itemBuilder: (BuildContext context, int index) {
        if (index == 0) {
          return _Totals(owedToMe: people.owedToMe, iOwe: people.iOwe);
        }
        final PersonSummary s = list[index - 1];
        final String tag = 'person-${s.person.id}';
        final Widget avatar = PersonAvatar(name: s.person.name);
        final ColorScheme colors = Theme.of(context).colorScheme;
        return ListTile(
          selected: twoPane && selectedId == s.person.id,
          selectedTileColor: colors.secondaryContainer,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          leading: twoPane ? avatar : Hero(tag: tag, child: avatar),
          title: Text(s.person.name),
          subtitle: Text(
            s.describe(MoneyFormat.format),
            style: TextStyle(
              color: s.isSettled
                  ? null
                  : s.balance.isNegative
                  ? colors.error
                  : Colors.green.shade700,
            ),
          ),
          trailing: Text('${s.openItems.length} open'),
          onTap: () {
            if (twoPane) {
              onSelect(s.person.id!);
            } else {
              unawaited(
                Navigator.pushNamed(
                  context,
                  Routes.personDetail,
                  arguments: PersonDetailArgs(
                    personId: s.person.id!,
                    heroTag: tag,
                  ),
                ),
              );
            }
          },
        );
      },
    );
  }
}

/// "Owed to you / You owe" summary card.
class _Totals extends StatelessWidget {
  const _Totals({required this.owedToMe, required this.iOwe});

  final Money owedToMe;
  final Money iOwe;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    Widget cell(String label, Money value, Color color) => Expanded(
      child: Column(
        children: <Widget>[
          Text(label, style: text.labelLarge),
          const SizedBox(height: 4),
          Text(
            MoneyFormat.format(value),
            style: text.titleLarge?.copyWith(
              color: color,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: <Widget>[
            cell('Owed to you', owedToMe, Colors.green.shade700),
            cell('You owe', iOwe, Theme.of(context).colorScheme.error),
          ],
        ),
      ),
    );
  }
}
