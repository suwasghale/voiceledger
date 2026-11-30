import 'package:material_ui/material_ui.dart';

import '../models/category.dart';
import '../models/money.dart';
import '../models/parsed_expense.dart';
import '../screens/expense_form/expense_form_screen.dart';
import '../utils/category_style.dart';

/// Lets the user fix what the parser understood before saving
/// (the "editable" part of the confirmation sheet). Returns the corrected
/// [ParsedExpense], or null if cancelled.
Future<ParsedExpense?> showParsedExpenseDialog(
  BuildContext context, {
  required ParsedExpense item,
  required List<Category> categories,
}) => showDialog<ParsedExpense>(
  context: context,
  builder: (_) => ParsedExpenseDialog(item: item, categories: categories),
);

/// Form for one parsed expense: amount, description, category, people.
class ParsedExpenseDialog extends StatefulWidget {
  /// Creates the dialog.
  const ParsedExpenseDialog({
    required this.item,
    required this.categories,
    super.key,
  });

  /// What the parser understood.
  final ParsedExpense item;

  /// Categories to choose from.
  final List<Category> categories;

  @override
  State<ParsedExpenseDialog> createState() => _ParsedExpenseDialogState();
}

class _ParsedExpenseDialogState extends State<ParsedExpenseDialog> {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  late final TextEditingController _amount = TextEditingController(
    text: widget.item.amount.minor % 100 == 0
        ? '${widget.item.amount.minor ~/ 100}'
        : widget.item.amount.major.toStringAsFixed(2),
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.item.description,
  );
  late final TextEditingController _split = TextEditingController(
    text: widget.item.splitWith.join(', '),
  );
  late final TextEditingController _paidBy = TextEditingController(
    text: widget.item.paidBy ?? '',
  );
  late int _categoryId = widget.item.category.id!;
  late bool _recurring = widget.item.isRecurring;

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    _split.dispose();
    _paidBy.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    final List<String> names = _split.text
        .split(',')
        .map((String n) => n.trim())
        .where((String n) => n.isNotEmpty)
        .toList();
    final String payer = _paidBy.text.trim();
    Navigator.pop(
      context,
      widget.item.copyWith(
        amount: Money.fromMajor(
          double.parse(_amount.text.replaceAll(',', '')),
          currency: widget.item.amount.currency,
        ),
        description: _description.text.trim(),
        category: widget.categories.firstWhere(
          (Category c) => c.id == _categoryId,
        ),
        splitWith: names,
        paidBy: payer.isEmpty ? null : payer,
        clearPaidBy: payer.isEmpty,
        isRecurring: _recurring,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Fix this expense'),
      content: Form(
        key: _form,
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextFormField(
                controller: _amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'Amount'),
                validator: ExpenseFormScreen.validateAmount,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _description,
                decoration: const InputDecoration(labelText: 'What for'),
                validator: ExpenseFormScreen.validateDescription,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: _categoryId,
                // isExpanded: the menu item may use the full width and
                // long names shrink with "…" instead of overflowing.
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Category'),
                items: <DropdownMenuItem<int>>[
                  for (final Category c in widget.categories)
                    DropdownMenuItem<int>(
                      value: c.id,
                      child: Row(
                        children: <Widget>[
                          Icon(
                            CategoryStyle.icon(c),
                            color: CategoryStyle.color(c),
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(c.name, overflow: TextOverflow.ellipsis),
                          ),
                        ],
                      ),
                    ),
                ],
                onChanged: (int? id) => setState(() => _categoryId = id!),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _split,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Split with (names, comma separated)',
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _paidBy,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  labelText: 'Paid by (empty = you)',
                ),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: _recurring,
                onChanged: (bool? v) => setState(() => _recurring = v ?? false),
                title: const Text('Every month'),
              ),
            ],
          ),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Done')),
      ],
    );
  }
}
