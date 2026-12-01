import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/expense.dart';
import '../../providers/expense_provider.dart';
import '../../routes.dart';
import '../../utils/money_format.dart';
import 'expense_form_screen.dart';

/// Opens the empty form with an **anonymous route** and waits for the
/// result. "Anonymous" = the page is built right here with
/// `MaterialPageRoute`, it has no name in routes.dart.
Future<void> openAddExpense(BuildContext context) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

  // push<Expense> → this Future completes with whatever the form passes to
  // Navigator.pop(context, …), or null if the user just went back.
  final Expense? saved = await Navigator.push<Expense>(
    context,
    MaterialPageRoute<Expense>(builder: (_) => const ExpenseFormScreen()),
  );
  if (saved == null) return;
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text('Saved ${MoneyFormat.format(saved.amount)}')),
    );
}

/// Opens [expense] in the form with the **named route** `/expense/edit`,
/// passing the expense as `arguments`.
Future<void> openEditExpense(BuildContext context, Expense expense) async {
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
  // Someone else's expense (synced from the API) is read-only here.
  if (expense.isShared) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            'Shared by ${expense.sharedFrom} – only they can change it.',
          ),
        ),
      );
    return;
  }
  final ExpenseProvider provider = context.read<ExpenseProvider>();

  final Expense? result = await Navigator.pushNamed<Expense>(
    context,
    Routes.editExpense,
    arguments: expense,
  );
  if (result == null) return;

  messenger.hideCurrentSnackBar();
  if (result.deleted) {
    messenger.showSnackBar(
      SnackBar(
        content: Text('Deleted ${MoneyFormat.format(result.amount)}'),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () => unawaited(provider.undoDelete(<Expense>[result])),
        ),
      ),
    );
  } else {
    messenger.showSnackBar(const SnackBar(content: Text('Changes saved')));
  }
}
