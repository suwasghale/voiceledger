import 'package:material_ui/material_ui.dart';

import '../models/person.dart';

/// What the person dialog returns.
typedef PersonFormResult = ({String name, String? phone, String? email});

/// Opens the add/edit person dialog; returns the entered values or null.
Future<PersonFormResult?> showPersonDialog(
  BuildContext context, {
  Person? initial,
}) => showDialog<PersonFormResult>(
  context: context,
  builder: (_) => PersonDialog(initial: initial),
);

/// Form for a person's name, phone and e-mail.
///
/// The e-mail matters later: when the server finds another VoiceLedger
/// user with this e-mail, shared expenses appear in their app (Phase 11).
class PersonDialog extends StatefulWidget {
  /// Creates the dialog (pre-filled when editing [initial]).
  const PersonDialog({this.initial, super.key});

  /// The person being edited, or null for a new one.
  final Person? initial;

  /// Name is required, max 40 characters.
  static String? validateName(String? v) {
    final String s = (v ?? '').trim();
    if (s.isEmpty) return 'Enter a name';
    if (s.length > 40) return 'Keep it under 40 characters';
    return null;
  }

  /// Phone is optional: digits, spaces, dashes and a leading +, 7–15 digits.
  static String? validatePhone(String? v) {
    final String s = (v ?? '').trim();
    if (s.isEmpty) return null;
    if (!RegExp(r'^\+?[\d\s-]+$').hasMatch(s)) return 'Digits only, e.g. 98XXXXXXXX';
    final int digits = s.replaceAll(RegExp(r'\D'), '').length;
    if (digits < 7 || digits > 15) return 'Between 7 and 15 digits';
    return null;
  }

  /// E-mail is optional but must look like name@domain.tld.
  static String? validateEmail(String? v) {
    final String s = (v ?? '').trim();
    if (s.isEmpty) return null;
    return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s)
        ? null
        : 'That does not look like an e-mail';
  }

  @override
  State<PersonDialog> createState() => _PersonDialogState();
}

class _PersonDialogState extends State<PersonDialog> {
  final GlobalKey<FormState> _form = GlobalKey<FormState>();
  late final TextEditingController _name = TextEditingController(
    text: widget.initial?.name,
  );
  late final TextEditingController _phone = TextEditingController(
    text: widget.initial?.phone,
  );
  late final TextEditingController _email = TextEditingController(
    text: widget.initial?.email,
  );

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    _email.dispose();
    super.dispose();
  }

  void _save() {
    if (!_form.currentState!.validate()) return;
    String? orNull(String s) => s.trim().isEmpty ? null : s.trim();
    Navigator.pop<PersonFormResult>(context, (
      name: _name.text.trim(),
      phone: orNull(_phone.text),
      email: orNull(_email.text),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.initial == null ? 'Add person' : 'Edit person'),
      content: Form(
        key: _form,
        autovalidateMode: AutovalidateMode.onUserInteractionIfError,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextFormField(
                controller: _name,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(labelText: 'Name'),
                validator: PersonDialog.validateName,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(
                  labelText: 'Phone (optional)',
                ),
                validator: PersonDialog.validatePhone,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(
                  labelText: 'E-mail (optional)',
                  helperText: 'Lets them see shared expenses in their app',
                ),
                validator: PersonDialog.validateEmail,
                onFieldSubmitted: (_) => _save(),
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
        FilledButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
