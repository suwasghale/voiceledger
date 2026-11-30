import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../models/parsed_expense.dart';
import '../utils/category_style.dart';
import '../utils/money_format.dart';

/// Shows what the parser understood, one card per expense, each with a
/// remove button.
///
/// This widget is **stateless**: it does not own the list. The parent
/// sheet owns it and passes it down; when the user taps ✕, this widget
/// only *reports* it through [onRemove] and the parent changes the list.
/// That is "lifting state up" – the state lives in the closest common
/// parent of everything that needs it.
class ParsedPreviewList extends StatelessWidget {
  /// Creates the preview.
  const ParsedPreviewList({
    required this.items,
    required this.onRemove,
    this.onEdit,
    super.key,
  });

  /// The parsed expenses to show.
  final List<ParsedExpense> items;

  /// Called with the index of the item the user removed.
  final ValueChanged<int> onRemove;

  /// Called with the index of the item the user tapped to edit.
  final ValueChanged<int>? onEdit;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: <Widget>[
        for (int i = 0; i < items.length; i++)
          _ParsedCard(
            item: items[i],
            onRemove: () => onRemove(i),
            onTap: onEdit == null ? null : () => onEdit!(i),
          ),
      ],
    );
  }
}

class _ParsedCard extends StatelessWidget {
  const _ParsedCard({required this.item, required this.onRemove, this.onTap});

  final ParsedExpense item;
  final VoidCallback onRemove;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Color color = CategoryStyle.color(item.category);
    final DateTime now = DateTime.now();
    final bool today =
        item.date.year == now.year &&
        item.date.month == now.month &&
        item.date.day == now.day;
    final List<String> details = <String>[
      item.category.name,
      if (!today) DateFormat('d MMM').format(item.date),
      if (item.splitWith.isNotEmpty) 'split with ${item.splitWith.join(', ')}',
      if (item.paidBy != null) 'paid by ${item.paidBy}',
      if (item.isRecurring) 'every month',
    ];

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          child: Icon(CategoryStyle.icon(item.category), color: color),
        ),
        title: Text(
          '${MoneyFormat.format(item.amount)}'
          '${item.description.isEmpty ? '' : ' · ${item.description}'}',
        ),
        subtitle: Text(details.join(' · ')),
        trailing: IconButton(
          tooltip: 'Remove',
          icon: const Icon(Icons.close),
          onPressed: onRemove,
        ),
      ),
    );
  }
}
