import 'package:material_ui/material_ui.dart';

import '../models/money.dart';
import '../utils/money_format.dart';

/// Opens the "Monthly budget" dialog and returns the amount the user
/// saved, or null if they cancelled.
///
/// The result travels back with `Navigator.pop(context, value)`: a dialog
/// is a route, so it can return data exactly like a pushed screen.
Future<Money?> showBudgetDialog(
  BuildContext context, {
  String title = 'Monthly budget',
  Money? current,
  String currency = Money.defaultCurrency,
}) => showDialog<Money>(
  context: context,
  builder: (_) =>
      BudgetDialog(title: title, current: current, currency: currency),
);

/// An [AlertDialog] with a validated [Form] for the monthly budget.
class BudgetDialog extends StatefulWidget {
  /// Creates the dialog, pre-filled with [current].
  const BudgetDialog({
    this.title = 'Monthly budget',
    this.current,
    this.currency = Money.defaultCurrency,
    super.key,
  });

  /// Dialog title.
  final String title;

  /// The budget already set, if any.
  final Money? current;

  /// Currency of the new budget.
  final String currency;

  /// Checks the typed text; returns an error message or null if valid.
  /// `static` and public so it can be unit-tested without a dialog.
  static String? validate(String? value) {
    final String text = (value ?? '').replaceAll(',', '').trim();
    if (text.isEmpty) return 'Enter an amount';
    final double? amount = double.tryParse(text);
    if (amount == null) return 'Numbers only, e.g. 30000';
    if (amount <= 0) return 'The budget must be more than 0';
    if (amount > 100000000) return 'That looks too big';
    return null;
  }

  @override
  State<BudgetDialog> createState() => _BudgetDialogState();
}

class _BudgetDialogState extends State<BudgetDialog> {
  // A GlobalKey lets us ask the Form to validate all its fields.
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    final Money? current = widget.current;
    _controller = TextEditingController(
      text: current == null ? '' : current.major.toStringAsFixed(0),
    );
  }

  @override
  void dispose() {
    _controller.dispose(); // controllers must be freed
    super.dispose();
  }

  void _save() {
    if (!_formKey.currentState!.validate()) return; // shows the errors
    final double amount = double.parse(_controller.text.replaceAll(',', ''));
    Navigator.pop(context, Money.fromMajor(amount, currency: widget.currency));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: Form(
        key: _formKey,
        child: TextFormField(
          controller: _controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          textInputAction: TextInputAction.done,
          onFieldSubmitted: (_) => _save(),
          decoration: InputDecoration(
            labelText: 'How much can you spend this month?',
            prefixText: '${MoneyFormat.symbol(widget.currency)} ',
            helperText: 'Used to work out what is safe to spend each day',
          ),
          validator: BudgetDialog.validate,
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
