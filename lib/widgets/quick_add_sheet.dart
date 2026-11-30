import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../models/expense.dart';
import '../models/parsed_expense.dart';
import '../parser/expense_parser.dart';
import '../providers/category_provider.dart';
import '../providers/expense_provider.dart';
import '../utils/money_format.dart';
import 'parsed_preview_list.dart';

/// Opens the quick-add sheet. When expenses were saved, shows a SnackBar
/// with **Undo** (which deletes them again).
Future<void> showQuickAddSheet(BuildContext context) async {
  final ExpenseProvider provider = context.read<ExpenseProvider>();
  final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);

  final List<Expense>? saved = await showModalBottomSheet<List<Expense>>(
    context: context,
    isScrollControlled: true, // lets the sheet grow above the keyboard
    showDragHandle: true,
    builder: (_) => const QuickAddSheet(),
  );
  if (saved == null || saved.isEmpty) return;

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(
          saved.length == 1
              ? 'Saved ${MoneyFormat.format(saved.single.amount)}'
              : 'Saved ${saved.length} expenses',
        ),
        action: SnackBarAction(
          label: 'Undo',
          onPressed: () {
            for (final Expense e in saved) {
              unawaited(provider.delete(e));
            }
          },
        ),
      ),
    );
}

/// Type a sentence, see what the parser understands, save.
///
/// Phase 8 adds the microphone; the spoken text goes through the same
/// parser and the same preview.
class QuickAddSheet extends StatefulWidget {
  /// Creates the sheet.
  const QuickAddSheet({super.key});

  @override
  State<QuickAddSheet> createState() => _QuickAddSheetState();
}

class _QuickAddSheetState extends State<QuickAddSheet> {
  final TextEditingController _text = TextEditingController();
  List<ParsedExpense> _items = const <ParsedExpense>[];
  bool _saving = false;

  /// Runs the parser on every key press and shows the result live.
  void _onChanged(String value) {
    final ExpenseProvider expenses = context.read<ExpenseProvider>();
    final ExpenseParser parser = ExpenseParser(
      categories: context.read<CategoryProvider>().categories,
      currency: expenses.currency,
      clock: expenses.clock,
    );
    setState(() => _items = parser.parse(value));
  }

  /// The child list reported a removal; the state lives here, so we change it.
  void _remove(int index) {
    setState(() => _items = <ParsedExpense>[..._items]..removeAt(index));
  }

  Future<void> _save() async {
    if (_items.isEmpty || _saving) return;
    setState(() => _saving = true);
    // Grab what we need from context before the `await`.
    final ExpenseProvider provider = context.read<ExpenseProvider>();
    final NavigatorState navigator = Navigator.of(context);
    final List<Expense> saved = await provider.addParsed(_items);
    navigator.pop(saved); // return the saved expenses to the caller
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme text = Theme.of(context).textTheme;
    final bool unclear = _text.text.trim().isNotEmpty && _items.isEmpty;

    return Padding(
      // Move the sheet up by the keyboard's height.
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('What did you spend?', style: text.titleLarge),
            const SizedBox(height: 12),
            TextField(
              controller: _text,
              autofocus: true,
              minLines: 1,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.done,
              onChanged: _onChanged,
              onSubmitted: (_) => unawaited(_save()),
              decoration: InputDecoration(
                hintText: 'Paid 850 for lunch, split with Aarav',
                prefixIcon: const Icon(Icons.edit_note),
                errorText: unclear ? 'No amount found yet' : null,
              ),
            ),
            const SizedBox(height: 12),
            ParsedPreviewList(items: _items, onRemove: _remove),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _items.isEmpty || _saving
                  ? null
                  : () => unawaited(_save()),
              icon: _saving
                  ? const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.check),
              label: Text(
                _items.length > 1 ? 'Save ${_items.length} expenses' : 'Save',
              ),
            ),
          ],
        ),
      ),
    );
  }
}
