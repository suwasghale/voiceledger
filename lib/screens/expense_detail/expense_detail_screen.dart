import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/app_repositories.dart';
import '../../data/data_exceptions.dart';
import '../../models/category.dart';
import '../../models/expense.dart';
import '../../models/expense_split.dart';
import '../../models/money.dart';
import '../../models/person.dart';
import '../../providers/category_provider.dart';
import '../../providers/expense_provider.dart';
import '../../routes.dart';
import '../../utils/money_format.dart';
import '../../widgets/expense_tile.dart';
import '../../widgets/receipt_section.dart';
import '../expense_form/open_expense_form.dart';
import '../people/person_detail_screen.dart';
import 'expense_actions.dart';

/// Arguments of the `/expense/detail` route.
class ExpenseDetailArgs {
  /// Creates the arguments.
  const ExpenseDetailArgs({required this.expenseId, this.heroTag});

  /// Which expense to show.
  final int expenseId;

  /// Hero tag of the list icon that should fly into this screen.
  final String? heroTag;
}

/// Full-screen details for phones (route `/expense/detail`).
class ExpenseDetailScreen extends StatelessWidget {
  /// Creates the screen.
  const ExpenseDetailScreen({required this.args, super.key});

  /// Which expense, and the hero tag.
  final ExpenseDetailArgs args;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Expense')),
      body: ExpenseDetailView(
        expenseId: args.expenseId,
        heroTag: args.heroTag,
        // After deleting, close this screen (the SnackBar offers Undo).
        onDeleted: () => Navigator.pop(context),
      ),
    );
  }
}

/// Everything the detail view shows, loaded in one go.
class _DetailData {
  const _DetailData({
    required this.expense,
    required this.category,
    required this.payer,
    required this.splits,
  });

  final Expense expense;
  final Category? category;
  final Person? payer;
  final List<({ExpenseSplit split, Person? person})> splits;
}

/// The details of one expense, without a Scaffold, so it can be a full
/// screen on phones *or* the right-hand pane on tablets.
///
/// The data comes from several tables (expense, category, person,
/// expense_split), loaded asynchronously and shown with a [FutureBuilder],
/// which rebuilds for each state of the Future: waiting → data or error.
class ExpenseDetailView extends StatefulWidget {
  /// Creates the view.
  const ExpenseDetailView({
    required this.expenseId,
    this.heroTag,
    this.onDeleted,
    super.key,
  });

  /// Which expense to show.
  final int expenseId;

  /// Hero tag for the big category icon (null = no Hero).
  final String? heroTag;

  /// Called after the user deleted the expense.
  final VoidCallback? onDeleted;

  @override
  State<ExpenseDetailView> createState() => _ExpenseDetailViewState();
}

class _ExpenseDetailViewState extends State<ExpenseDetailView> {
  Future<_DetailData>? _future;
  int _loadedRevision = -1;

  Future<_DetailData> _load() async {
    final AppRepositories repos = context.read<AppRepositories>();
    final CategoryProvider categories = context.read<CategoryProvider>();

    final Expense? expense = await repos.expenses.getById(widget.expenseId);
    if (expense == null) throw NotFoundException('Expense ${widget.expenseId}');
    final int? payerId = expense.paidByPersonId;
    final Person? payer = payerId == null
        ? null
        : await repos.people.getById(payerId);
    final List<ExpenseSplit> splits = await repos.expenses.splitsFor(
      expense.id!,
    );
    return _DetailData(
      expense: expense,
      category: categories.byId(expense.categoryId),
      payer: payer,
      splits: <({ExpenseSplit split, Person? person})>[
        for (final ExpenseSplit s in splits)
          (split: s, person: await repos.people.getById(s.personId)),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    // Reload whenever any expense changed (e.g. after "Edit" here).
    final int revision = context.watch<ExpenseProvider>().revision;
    if (revision != _loadedRevision) {
      _loadedRevision = revision;
      _future = _load();
    }

    return FutureBuilder<_DetailData>(
      future: _future,
      builder: (BuildContext context, AsyncSnapshot<_DetailData> snapshot) {
        if (snapshot.hasError) {
          return Center(
            child: Text(
              snapshot.error is NotFoundException
                  ? 'This expense no longer exists.'
                  : 'Could not load this expense.',
            ),
          );
        }
        final _DetailData? data = snapshot.data;
        if (data == null) {
          return const Center(
            child: CircularProgressIndicator(semanticsLabel: 'Loading'),
          );
        }
        return _DetailContent(
          data: data,
          heroTag: widget.heroTag,
          onDeleted: widget.onDeleted,
        );
      },
    );
  }
}

class _DetailContent extends StatelessWidget {
  const _DetailContent({
    required this.data,
    required this.heroTag,
    required this.onDeleted,
  });

  final _DetailData data;
  final String? heroTag;
  final VoidCallback? onDeleted;

  @override
  Widget build(BuildContext context) {
    final Expense e = data.expense;
    final TextTheme text = Theme.of(context).textTheme;
    final ColorScheme colors = Theme.of(context).colorScheme;
    final String title = e.description.trim().isEmpty
        ? (data.category?.name ?? 'Expense')
        : e.description[0].toUpperCase() + e.description.substring(1);
    final Widget avatar = CategoryAvatar(category: data.category, radius: 36);
    final String? tag = heroTag;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: <Widget>[
        Center(child: tag == null ? avatar : Hero(tag: tag, child: avatar)),
        const SizedBox(height: 16),
        Text(
          MoneyFormat.format(e.amount),
          textAlign: TextAlign.center,
          style: text.displaySmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        Text(title, textAlign: TextAlign.center, style: text.titleLarge),
        if (e.deleted)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              'Deleted',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.error),
            ),
          ),
        const SizedBox(height: 12),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: <Widget>[
            Chip(label: Text(data.category?.name ?? '—')),
            Chip(label: Text(e.paymentMethod.label)),
            if (e.sharedFrom case final String owner)
              Chip(
                avatar: const Icon(Icons.cloud_download_outlined, size: 18),
                label: Text('Shared by $owner'),
              ),
            if (e.isRecurring)
              const Chip(
                avatar: Icon(Icons.repeat, size: 18),
                label: Text('Every month'),
              ),
          ],
        ),
        const Divider(height: 32),
        ListTile(
          leading: const Icon(Icons.event),
          title: Text(DateFormat('EEEE d MMMM yyyy').format(e.dateTime)),
          subtitle: Text(DateFormat.jm().format(e.dateTime)),
        ),
        ListTile(
          leading: const Icon(Icons.person_outline),
          title: Text('Paid by ${data.payer?.name ?? 'you'}'),
        ),
        ListTile(
          leading: const Icon(Icons.place_outlined),
          title: Text(
            e.hasLocation
                ? '${e.lat!.toStringAsFixed(4)}, ${e.lng!.toStringAsFixed(4)}'
                : 'No location saved',
          ),
        ),
        ReceiptSection(expense: e),
        if (data.splits.isNotEmpty) ...<Widget>[
          const Divider(height: 32),
          Text('Split', style: text.titleMedium),
          for (final ({ExpenseSplit split, Person? person}) s in data.splits)
            ListTile(
              // Tap a name to open that person's page.
              onTap: () => unawaited(
                Navigator.pushNamed(
                  context,
                  Routes.personDetail,
                  arguments: PersonDetailArgs(personId: s.split.personId),
                ),
              ),
              leading: Icon(
                s.split.settled ? Icons.check_circle : Icons.schedule,
                color: s.split.settled ? Colors.green : colors.outline,
              ),
              title: Text(s.person?.name ?? 'Someone'),
              subtitle: Text(
                e.paidByMe
                    ? (s.split.settled ? 'Paid you back' : 'Owes you')
                    : (s.split.settled ? 'You paid back' : 'You owe'),
              ),
              trailing: Text(
                MoneyFormat.format(
                  Money(s.split.shareMinor, currency: e.amount.currency),
                ),
              ),
            ),
        ],
        const SizedBox(height: 24),
        if (!e.deleted)
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: <Widget>[
              // Expenses shared by another user are read-only.
              if (!e.isShared)
                FilledButton.tonalIcon(
                  onPressed: () => unawaited(openEditExpense(context, e)),
                  icon: const Icon(Icons.edit_outlined),
                  label: const Text('Edit'),
                ),
              FilledButton.tonalIcon(
                onPressed: () => unawaited(ExpenseActions.share(context, e)),
                icon: const Icon(Icons.share_outlined),
                label: const Text('Share'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  if (await ExpenseActions.delete(context, e)) onDeleted?.call();
                },
                icon: Icon(Icons.delete_outline, color: colors.error),
                label: Text('Delete', style: TextStyle(color: colors.error)),
              ),
            ],
          ),
      ],
    );
  }
}
