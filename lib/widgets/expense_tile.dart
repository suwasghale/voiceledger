import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/category.dart';
import '../models/expense.dart';
import '../utils/category_style.dart';
import '../utils/money_format.dart';

/// One expense as a list row: category icon, description, time, amount.
///
/// Reused by the dashboard, History and People screens.
class ExpenseTile extends StatelessWidget {
  /// Creates a row for [expense] in [category].
  const ExpenseTile({
    required this.expense,
    required this.category,
    this.showDate = false,
    this.onTap,
    this.onLongPress,
    super.key,
  });

  /// The expense to show.
  final Expense expense;

  /// Its category (null while categories are still loading).
  final Category? category;

  /// Show the date as well as the time (History); Home shows time only.
  final bool showDate;

  /// Called when the row is tapped.
  final VoidCallback? onTap;

  /// Called on a long press (History's menu).
  final VoidCallback? onLongPress;

  /// "lunch and coffee" → "Lunch and coffee"; empty → category name.
  String get title {
    final String d = expense.description.trim();
    if (d.isEmpty) return category?.name ?? 'Expense';
    return d[0].toUpperCase() + d.substring(1);
  }

  @override
  Widget build(BuildContext context) {
    final Color color = CategoryStyle.color(category);
    final String when = showDate
        ? DateFormat('d MMM, h:mm a').format(expense.dateTime)
        : DateFormat.jm().format(expense.dateTime);
    final List<String> details = <String>[
      category?.name ?? '',
      when,
      if (!expense.paidByMe) 'paid by a friend',
      if (expense.isRecurring) 'monthly',
    ];

    return ListTile(
      onTap: onTap,
      onLongPress: onLongPress,
      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
      leading: CircleAvatar(
        backgroundColor: color.withValues(alpha: 0.15),
        child: Icon(CategoryStyle.icon(category), color: color),
      ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        details.where((String s) => s.isNotEmpty).join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Text(
        MoneyFormat.format(expense.amount),
        style: Theme.of(
          context,
        ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
      ),
    );
  }
}
