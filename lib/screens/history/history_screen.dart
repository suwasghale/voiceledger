import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/app_repositories.dart';
import '../../models/category.dart';
import '../../models/expense.dart';
import '../../providers/category_provider.dart';
import '../../providers/expense_provider.dart';
import '../../providers/history_controller.dart';
import '../../providers/settings_provider.dart';
import '../../routes.dart';
import '../../utils/category_style.dart';
import '../../utils/day_grouping.dart';
import '../../utils/money_format.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/expense_tile.dart';
import '../expense_detail/expense_actions.dart';
import '../expense_detail/expense_detail_screen.dart';

/// Every expense, grouped by day, with search and a category filter.
///
/// * As a **tab** (`category == null`): no Scaffold of its own.
/// * As the **named route** `/history` with a [Category] argument (from
///   the Categories grid): its own Scaffold, pre-filtered.
///
/// On wide layouts it becomes **master–detail**: list on the left, the
/// selected expense on the right (no navigation needed).
class HistoryScreen extends StatelessWidget {
  /// Creates the screen, optionally pre-filtered to [category].
  const HistoryScreen({this.category, super.key});

  /// Category filter passed as a route argument, or null for the tab.
  final Category? category;

  /// Body width from which the list and the details sit side by side.
  static const double twoPaneWidth = 700;

  @override
  Widget build(BuildContext context) {
    // A provider that belongs to THIS screen only (created here, disposed
    // with the screen). The proxy part reloads it whenever ExpenseProvider
    // reports a change anywhere in the app.
    final Widget body = ChangeNotifierProxyProvider<
      ExpenseProvider,
      HistoryController
    >(
      create: (BuildContext context) => HistoryController(
        context.read<AppRepositories>().expenses,
        categoryId: category?.id,
      ),
      update: (_, ExpenseProvider expenses, HistoryController? history) =>
          history!..onDataChanged(expenses.revision),
      child: const _HistoryBody(),
    );

    final Category? c = category;
    if (c == null) return body;
    return Scaffold(
      appBar: AppBar(title: Text('${c.name} history')),
      body: body,
    );
  }
}

class _HistoryBody extends StatelessWidget {
  const _HistoryBody();

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final bool twoPane = constraints.maxWidth >= HistoryScreen.twoPaneWidth;
        final Widget list = _HistoryList(twoPane: twoPane);
        if (!twoPane) return list;

        final int? selected = context.watch<HistoryController>().selectedId;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(width: constraints.maxWidth * 0.45, child: list),
            const VerticalDivider(width: 1),
            Expanded(
              child: selected == null
                  ? const EmptyState(
                      icon: Icons.touch_app_outlined,
                      title: 'Select an expense',
                      message: 'Its details appear here.',
                    )
                  : ExpenseDetailView(
                      // A new key per expense = a fresh view (and Future).
                      key: ValueKey<int>(selected),
                      expenseId: selected,
                      onDeleted: () =>
                          context.read<HistoryController>().select(null),
                    ),
            ),
          ],
        );
      },
    );
  }
}

class _HistoryList extends StatelessWidget {
  const _HistoryList({required this.twoPane});

  final bool twoPane;

  @override
  Widget build(BuildContext context) {
    final HistoryController history = context.watch<HistoryController>();
    final CategoryProvider categories = context.watch<CategoryProvider>();
    final String currency = context.watch<SettingsProvider>().currency;
    final DateTime now = context.read<ExpenseProvider>().clock();

    Widget content;
    if (history.isLoading) {
      content = const Center(child: CircularProgressIndicator());
    } else if (history.error != null) {
      content = Center(
        child: TextButton.icon(
          onPressed: () => unawaited(history.load()),
          icon: const Icon(Icons.refresh),
          label: const Text('Could not load. Try again'),
        ),
      );
    } else if (history.items.isEmpty) {
      content = EmptyState(
        icon: Icons.search_off,
        title: history.search.isEmpty && history.categoryId == null
            ? 'No expenses yet'
            : 'Nothing found',
        message: history.search.isEmpty
            ? 'Expenses you add appear here, grouped by day.'
            : 'No expense matches "${history.search}".',
      );
    } else {
      // Flatten groups into one list of rows: a header, its expenses,
      // the next header… so a single ListView.builder can show them.
      final List<Object> rows = <Object>[
        for (final DayGroup g in DayGrouping.group(
          history.items,
          currency: currency,
        )) ...<Object>[g, ...g.items],
      ];
      content = ListView.builder(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
        itemCount: rows.length,
        itemBuilder: (BuildContext context, int index) {
          final Object row = rows[index];
          if (row is DayGroup) return _DayHeader(group: row, now: now);
          final Expense e = row as Expense;
          final String tag = 'history-${e.id}';
          return ExpenseTile(
            expense: e,
            category: categories.byId(e.categoryId),
            heroTag: twoPane ? null : tag,
            selected: twoPane && history.selectedId == e.id,
            onTap: () {
              if (twoPane) {
                history.select(e.id);
              } else {
                unawaited(
                  Navigator.pushNamed(
                    context,
                    Routes.expenseDetail,
                    arguments: ExpenseDetailArgs(expenseId: e.id!, heroTag: tag),
                  ),
                );
              }
            },
            onLongPress: () => unawaited(ExpenseActions.showMenu(context, e)),
          );
        },
      );
    }

    return Column(
      children: <Widget>[
        const _SearchField(),
        _CategoryChips(categories: categories.categories),
        const SizedBox(height: 4),
        Expanded(child: content),
      ],
    );
  }
}

/// The search box. Stateful because it owns its TextEditingController
/// (needed for the clear button).
class _SearchField extends StatefulWidget {
  const _SearchField();

  @override
  State<_SearchField> createState() => _SearchFieldState();
}

class _SearchFieldState extends State<_SearchField> {
  final TextEditingController _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final HistoryController history = context.read<HistoryController>();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: SearchBar(
        controller: _text,
        hintText: 'Search expenses',
        leading: const Icon(Icons.search),
        elevation: const WidgetStatePropertyAll<double>(0),
        onChanged: (String v) {
          history.setSearch(v);
          setState(() {}); // show / hide the clear button
        },
        trailing: <Widget>[
          if (_text.text.isNotEmpty)
            IconButton(
              tooltip: 'Clear search',
              icon: const Icon(Icons.close),
              onPressed: () {
                _text.clear();
                history.setSearch('');
                setState(() {});
              },
            ),
        ],
      ),
    );
  }
}

/// One chip per category; "All" removes the filter.
class _CategoryChips extends StatelessWidget {
  const _CategoryChips({required this.categories});

  final List<Category> categories;

  @override
  Widget build(BuildContext context) {
    final HistoryController history = context.watch<HistoryController>();
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: const Text('All'),
              selected: history.categoryId == null,
              onSelected: (_) => history.setCategory(null),
            ),
          ),
          for (final Category c in categories)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                avatar: Icon(CategoryStyle.icon(c), color: CategoryStyle.color(c)),
                label: Text(c.name),
                selected: history.categoryId == c.id,
                onSelected: (bool on) => history.setCategory(on ? c.id : null),
              ),
            ),
        ],
      ),
    );
  }
}

class _DayHeader extends StatelessWidget {
  const _DayHeader({required this.group, required this.now});

  final DayGroup group;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final TextStyle? style = Theme.of(context).textTheme.labelLarge?.copyWith(
      color: Theme.of(context).colorScheme.primary,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 4),
      child: Row(
        children: <Widget>[
          Text(DayGrouping.label(group.day, now), style: style),
          const Spacer(),
          Text(MoneyFormat.format(group.total), style: style),
        ],
      ),
    );
  }
}
