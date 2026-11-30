import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/category.dart';
import '../../models/expense.dart';
import '../../providers/category_provider.dart';
import '../../providers/expense_provider.dart';
import '../../services/share_service.dart';
import '../../utils/day_grouping.dart';
import '../../utils/money_format.dart';
import '../expense_form/open_expense_form.dart';

/// Actions on one expense, shared by History, the detail screen and the
/// tablet detail pane, so they behave the same everywhere.
abstract final class ExpenseActions {
  /// Shares a one-line summary through Android's share sheet.
  static Future<void> share(BuildContext context, Expense expense) async {
    final Category? category = context.read<CategoryProvider>().byId(
      expense.categoryId,
    );
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    try {
      await context.read<ShareService>().shareText(
        DayGrouping.shareText(expense, category),
        subject: 'Expense',
      );
    } on PlatformException catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('Could not share: ${e.message}')),
      );
    }
  }

  /// Asks "Delete this expense?"; returns true when the user confirmed.
  static Future<bool> confirmDelete(BuildContext context, Expense expense) async {
    final bool? sure = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        icon: const Icon(Icons.delete_outline),
        title: const Text('Delete this expense?'),
        content: Text(
          '${MoneyFormat.format(expense.amount)} will be removed. '
          'You can undo this straight afterwards.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return sure ?? false;
  }

  /// Confirms, deletes and shows "Deleted … Undo". Returns true if deleted.
  static Future<bool> delete(BuildContext context, Expense expense) async {
    final ExpenseProvider provider = context.read<ExpenseProvider>();
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    if (!await confirmDelete(context, expense)) return false;
    await provider.delete(expense);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Deleted ${MoneyFormat.format(expense.amount)}'),
          action: SnackBarAction(
            label: 'Undo',
            onPressed: () => unawaited(provider.undoDelete(<Expense>[expense])),
          ),
        ),
      );
    return true;
  }

  /// The long-press menu: Edit / Share / Delete, as a bottom sheet.
  static Future<void> showMenu(BuildContext context, Expense expense) async {
    // The sheet returns which action was chosen; we run it afterwards with
    // the list's context (the sheet's own context is gone by then).
    final String? action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (BuildContext sheet) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: const Text('Edit'),
              onTap: () => Navigator.pop(sheet, 'edit'),
            ),
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: const Text('Share'),
              onTap: () => Navigator.pop(sheet, 'share'),
            ),
            ListTile(
              leading: Icon(
                Icons.delete_outline,
                color: Theme.of(sheet).colorScheme.error,
              ),
              title: const Text('Delete'),
              onTap: () => Navigator.pop(sheet, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    switch (action) {
      case 'edit':
        await openEditExpense(context, expense);
      case 'share':
        await share(context, expense);
      case 'delete':
        await delete(context, expense);
    }
  }
}
