import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/category.dart';
import '../../models/parsed_expense.dart';
import '../../parser/expense_parser.dart';
import '../../providers/category_provider.dart';
import '../../utils/category_style.dart';

/// Edit the words that make the voice parser choose each category.
///
/// At the top is a "try it" box: type a sentence and see which category
/// the parser picks with the *current* keywords.
class KeywordsScreen extends StatefulWidget {
  /// Creates the screen.
  const KeywordsScreen({super.key});

  @override
  State<KeywordsScreen> createState() => _KeywordsScreenState();
}

class _KeywordsScreenState extends State<KeywordsScreen> {
  String _tryText = '';

  Future<void> _edit(Category category) async {
    final CategoryProvider provider = context.read<CategoryProvider>();
    final List<String>? keywords = await showDialog<List<String>>(
      context: context,
      builder: (_) => _KeywordDialog(category: category),
    );
    if (keywords != null) await provider.updateKeywords(category, keywords);
  }

  @override
  Widget build(BuildContext context) {
    final List<Category> categories = context
        .watch<CategoryProvider>()
        .categories;
    final List<ParsedExpense> tried = categories.isEmpty
        ? const <ParsedExpense>[]
        : ExpenseParser(categories: categories).parse(_tryText);

    return Scaffold(
      appBar: AppBar(title: const Text('Category keywords')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          TextField(
            decoration: InputDecoration(
              labelText: 'Try a sentence',
              hintText: 'chiya 40',
              prefixIcon: const Icon(Icons.science_outlined),
              helperText: tried.isEmpty
                  ? 'Type something with an amount'
                  : 'Category: ${tried.map((ParsedExpense e) => e.category.name).join(', ')}',
            ),
            onChanged: (String v) => setState(() => _tryText = v),
          ),
          const SizedBox(height: 16),
          for (final Category c in categories)
            Card(
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: CategoryStyle.color(c).withValues(alpha: 0.15),
                  child: Icon(
                    CategoryStyle.icon(c),
                    color: CategoryStyle.color(c),
                  ),
                ),
                title: Text(c.name),
                subtitle: Text(
                  c.keywords.isEmpty ? 'No keywords' : c.keywords.join(', '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => unawaited(_edit(c)),
              ),
            ),
        ],
      ),
    );
  }
}

/// Dialog with one text field: keywords separated by commas.
class _KeywordDialog extends StatefulWidget {
  const _KeywordDialog({required this.category});

  final Category category;

  @override
  State<_KeywordDialog> createState() => _KeywordDialogState();
}

class _KeywordDialogState extends State<_KeywordDialog> {
  late final TextEditingController _text = TextEditingController(
    text: widget.category.keywords.join(', '),
  );

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('${widget.category.name} keywords'),
      content: TextField(
        controller: _text,
        autofocus: true,
        minLines: 2,
        maxLines: 5,
        decoration: const InputDecoration(
          helperText: 'Separate words with commas',
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          // Return the cleaned list to the screen that opened the dialog.
          onPressed: () =>
              Navigator.pop(context, Category.splitKeywords(_text.text)),
          child: const Text('Save'),
        ),
      ],
    );
  }
}
