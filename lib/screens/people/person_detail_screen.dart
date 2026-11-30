import 'dart:async';

import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../data/data_exceptions.dart';
import '../../models/expense_split.dart';
import '../../models/money.dart';
import '../../models/person.dart';
import '../../models/person_summary.dart';
import '../../providers/expense_provider.dart';
import '../../providers/people_provider.dart';
import '../../services/share_service.dart';
import '../../utils/money_format.dart';
import '../../utils/settle_up.dart';
import '../../widgets/person_avatar.dart';
import '../../widgets/person_dialog.dart';

/// Arguments of the `/people/detail` route.
class PersonDetailArgs {
  /// Creates the arguments.
  const PersonDetailArgs({required this.personId, this.heroTag});

  /// Which person.
  final int personId;

  /// Hero tag of the list avatar that flies in.
  final String? heroTag;
}

/// Full-screen person page for phones (route `/people/detail`).
class PersonDetailScreen extends StatelessWidget {
  /// Creates the screen.
  const PersonDetailScreen({required this.args, super.key});

  /// Which person.
  final PersonDetailArgs args;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Person')),
      body: PersonDetailView(
        personId: args.personId,
        heroTag: args.heroTag,
        onDeleted: () => Navigator.pop(context),
      ),
    );
  }
}

/// One person: balance, Settle up, Mark as settled, shared expenses.
/// No Scaffold, so it also works as the tablet's right-hand pane.
class PersonDetailView extends StatelessWidget {
  /// Creates the view.
  const PersonDetailView({
    required this.personId,
    this.heroTag,
    this.onDeleted,
    super.key,
  });

  /// Which person.
  final int personId;

  /// Hero tag for the big avatar (null = no Hero).
  final String? heroTag;

  /// Called after the person was deleted.
  final VoidCallback? onDeleted;

  // ------------------------------------------------------------ actions ---

  Future<void> _settleUp(BuildContext context, PersonSummary s) async {
    final String? text = SettleUp.message(s);
    if (text == null) return;
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<ShareService>().shareText(
        text,
        subject: 'Settling up',
      );
    } on PlatformException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('Could not share: ${e.message}')));
    }
  }

  Future<void> _markAllSettled(BuildContext context, PersonSummary s) async {
    final ExpenseProvider expenses = context.read<ExpenseProvider>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final List<ExpenseSplit> open = <ExpenseSplit>[
      for (final SharedItem i in s.openItems) i.split,
    ];
    final bool? sure = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: Text('Settle up with ${s.person.name}?'),
        content: Text(
          'Marks ${open.length} shared expense${open.length == 1 ? '' : 's'} '
          'as paid back. Do this after the money has changed hands.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Mark as settled'),
          ),
        ],
      ),
    );
    if (sure != true) return;
    await expenses.setSettled(open, settled: true);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Settled up with ${s.person.name}'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () =>
                unawaited(expenses.setSettled(open, settled: false)),
          ),
        ),
      );
  }

  Future<void> _edit(BuildContext context, Person person) async {
    final PeopleProvider people = context.read<PeopleProvider>();
    final PersonFormResult? r = await showPersonDialog(context, initial: person);
    if (r == null) return;
    await people.updatePerson(
      person.copyWith(name: r.name, phone: r.phone, email: r.email),
    );
  }

  Future<void> _delete(BuildContext context, Person person) async {
    final PeopleProvider people = context.read<PeopleProvider>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await people.deletePerson(person.id!);
      onDeleted?.call();
      messenger.showSnackBar(SnackBar(content: Text('Deleted ${person.name}')));
    } on PersonHasSplitsException {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${person.name} still has shared expenses, so they cannot be deleted.',
          ),
        ),
      );
    }
  }

  // -------------------------------------------------------------- build ---

  @override
  Widget build(BuildContext context) {
    final PeopleProvider people = context.watch<PeopleProvider>();
    final PersonSummary? s = people.byId(personId);
    if (s == null) {
      return Center(
        child: people.isLoading
            ? const CircularProgressIndicator()
            : const Text('This person no longer exists.'),
      );
    }

    final TextTheme text = Theme.of(context).textTheme;
    final ColorScheme colors = Theme.of(context).colorScheme;
    final Color balanceColor = s.isSettled
        ? colors.onSurfaceVariant
        : s.balance.isNegative
        ? colors.error
        : Colors.green.shade700;
    final Widget avatar = PersonAvatar(name: s.person.name, radius: 40);
    final String? tag = heroTag;
    final String contact = <String?>[s.person.phone, s.person.email]
        .whereType<String>()
        .join(' · ');

    return ListView(
      padding: const EdgeInsets.all(24),
      children: <Widget>[
        Center(child: tag == null ? avatar : Hero(tag: tag, child: avatar)),
        const SizedBox(height: 12),
        Text(s.person.name, textAlign: TextAlign.center, style: text.headlineSmall),
        if (contact.isNotEmpty)
          Text(contact, textAlign: TextAlign.center, style: text.bodyMedium),
        const SizedBox(height: 12),
        Text(
          s.describe(MoneyFormat.format),
          textAlign: TextAlign.center,
          style: text.titleLarge?.copyWith(
            color: balanceColor,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          runSpacing: 8,
          children: <Widget>[
            if (!s.isSettled) ...<Widget>[
              FilledButton.icon(
                onPressed: () => unawaited(_settleUp(context, s)),
                icon: const Icon(Icons.send_outlined),
                label: const Text('Settle up'),
              ),
              FilledButton.tonalIcon(
                onPressed: () => unawaited(_markAllSettled(context, s)),
                icon: const Icon(Icons.done_all),
                label: const Text('Mark as settled'),
              ),
            ],
            OutlinedButton.icon(
              onPressed: () => unawaited(_edit(context, s.person)),
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit'),
            ),
            if (s.items.isEmpty)
              OutlinedButton.icon(
                onPressed: () => unawaited(_delete(context, s.person)),
                icon: Icon(Icons.delete_outline, color: colors.error),
                label: Text('Delete', style: TextStyle(color: colors.error)),
              ),
          ],
        ),
        const Divider(height: 40),
        Text('Shared expenses', style: text.titleMedium),
        if (s.items.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('Nothing shared yet.'),
          ),
        for (final SharedItem i in s.items) _SharedItemTile(item: i),
      ],
    );
  }
}

/// One shared expense with a check box for "paid back".
class _SharedItemTile extends StatelessWidget {
  const _SharedItemTile({required this.item});

  final SharedItem item;

  @override
  Widget build(BuildContext context) {
    final String what = item.expense.description.trim().isEmpty
        ? 'Expense'
        : item.expense.description.trim();
    final Money share = Money(
      item.split.shareMinor,
      currency: item.expense.amount.currency,
    );
    final String direction = item.expense.paidByMe ? 'owes you' : 'you owe';
    return CheckboxListTile(
      contentPadding: EdgeInsets.zero,
      value: item.split.settled,
      onChanged: (bool? v) => unawaited(
        context.read<ExpenseProvider>().setSettled(<ExpenseSplit>[
          item.split,
        ], settled: v ?? false),
      ),
      title: Text('${what[0].toUpperCase()}${what.substring(1)}'),
      subtitle: Text(
        '${DateFormat('d MMM').format(item.expense.dateTime)} · '
        '$direction ${MoneyFormat.format(share)}'
        '${item.split.settled ? ' · settled' : ''}',
      ),
      secondary: Text(
        MoneyFormat.format(item.expense.amount),
        style: Theme.of(context).textTheme.labelLarge,
      ),
    );
  }
}
