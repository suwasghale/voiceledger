import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/expense.dart';
import '../../providers/category_provider.dart';
import '../../providers/expense_provider.dart';
import '../../utils/breakpoints.dart';
import '../../utils/money_format.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/expense_tile.dart';
import '../expense_form/open_expense_form.dart';
import 'dashboard_header.dart';

/// Home dashboard tab: the "Safe to spend" ring and today's expenses.
///
/// Phone portrait: one scrolling list (header first, then expenses).
/// Wide screens: header on the left, today's list on the right.
class HomeScreen extends StatelessWidget {
  /// Creates the home tab.
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final ExpenseProvider expenses = context.watch<ExpenseProvider>();

    // Loading and error states.
    if (expenses.isLoading) {
      return const Center(
        child: CircularProgressIndicator(semanticsLabel: 'Loading expenses'),
      );
    }
    if (expenses.error != null) {
      return _ErrorView(onRetry: expenses.load);
    }

    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        if (constraints.maxWidth < Breakpoints.medium) {
          return const TodayExpenseList(header: DashboardHeader());
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SizedBox(
              width: constraints.maxWidth * 0.42,
              child: const SingleChildScrollView(
                padding: EdgeInsets.all(16),
                child: DashboardHeader(),
              ),
            ),
            const VerticalDivider(width: 1),
            const Expanded(child: TodayExpenseList()),
          ],
        );
      },
    );
  }
}

/// Today's expenses in a `ListView.builder`, with swipe-to-delete.
///
/// `ListView.builder` only builds the rows that are on screen, so it stays
/// fast even with hundreds of items. An optional [header] is shown as the
/// first row so that everything scrolls together on small phones.
class TodayExpenseList extends StatelessWidget {
  /// Creates the list.
  const TodayExpenseList({this.header, super.key});

  /// Optional first row (the dashboard header on phones).
  final Widget? header;

  @override
  Widget build(BuildContext context) {
    final ExpenseProvider provider = context.watch<ExpenseProvider>();
    final CategoryProvider categories = context.watch<CategoryProvider>();
    final List<Expense> items = provider.today;

    final List<Widget> top = <Widget>[
      ?header,
      _TodayTitle(total: MoneyFormat.format(provider.todaySpent)),
    ];

    return ListView.builder(
      // Extra space at the bottom so the last row is not under the button.
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
      itemCount: top.length + (items.isEmpty ? 1 : items.length),
      itemBuilder: (BuildContext context, int index) {
        if (index < top.length) return top[index];
        if (items.isEmpty) {
          return const EmptyState(
            title: 'No expenses today',
            message: 'Tap the keyboard to try an example, or speak.\n'
                'Tea 50 and petrol 500  •  चिया ५० अनि पेट्रोल ५००',
          );
        }
        final Expense expense = items[index - top.length];
        return _DismissibleExpense(
          expense: expense,
          child: ExpenseTile(
            expense: expense,
            category: categories.byId(expense.categoryId),
            onTap: () => unawaited(openEditExpense(context, expense)),
          ),
        );
      },
    );
  }
}

/// Wraps a row so it can be swiped away (delete) with an Undo SnackBar.
class _DismissibleExpense extends StatelessWidget {
  const _DismissibleExpense({required this.expense, required this.child});

  final Expense expense;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    return Dismissible(
      // The key tells Flutter which row is which after the list changes.
      key: ValueKey<int>(expense.id!),
      direction: DismissDirection.endToStart, // swipe right-to-left
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 24),
        decoration: BoxDecoration(
          color: colors.errorContainer,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(Icons.delete_outline, color: colors.onErrorContainer),
      ),
      onDismissed: (_) {
        // Read everything we need *before* the row disappears.
        final ExpenseProvider provider = context.read<ExpenseProvider>();
        final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
        unawaited(provider.delete(expense));
        messenger
          ..hideCurrentSnackBar()
          ..showSnackBar(
            SnackBar(
              content: Text('Deleted ${MoneyFormat.format(expense.amount)}'),
              action: SnackBarAction(
                label: 'Undo',
                onPressed: () =>
                    unawaited(provider.undoDelete(<Expense>[expense])),
              ),
            ),
          );
      },
      child: child,
    );
  }
}

class _TodayTitle extends StatelessWidget {
  const _TodayTitle({required this.total});

  final String total;

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 16, 8, 4),
      child: Row(
        children: <Widget>[
          Text('Today', style: text.titleLarge),
          const Spacer(),
          Text(total, style: text.titleMedium),
        ],
      ),
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.onRetry});

  final Future<void> Function() onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.error_outline,
              size: 48,
              color: Theme.of(context).colorScheme.error,
            ),
            const SizedBox(height: 12),
            const Text('Could not load your expenses.'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => unawaited(onRetry()),
              child: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}
