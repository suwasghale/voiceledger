import 'dart:async';

import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../models/category.dart';
import '../../models/expense.dart';
import '../../models/expense_draft.dart';
import '../../models/money.dart';
import '../../models/payment_method.dart';
import '../../providers/category_provider.dart';
import '../../providers/expense_provider.dart';
import '../../providers/settings_provider.dart';
import '../../services/location_service.dart';
import '../../services/photo_service.dart';
import '../../utils/category_style.dart';
import '../../utils/location_capture.dart';
import '../../utils/money_format.dart';
import '../../widgets/receipt_section.dart';
import '../expense_detail/expense_actions.dart';

/// The manual add / edit form – the fallback when voice is not handy.
///
/// * **Add**: opened with an *anonymous* route
///   (`Navigator.push(context, MaterialPageRoute(...))`).
/// * **Edit**: opened with the *named* route `/expense/edit` and the
///   expense as `arguments`.
///
/// Either way the screen **returns a result** with
/// `Navigator.pop(context, expense)`: the saved expense, or – after
/// "Delete" – the expense marked as deleted, so the caller can offer Undo.
class ExpenseFormScreen extends StatefulWidget {
  /// Creates the form; pass [initial] to edit an existing expense.
  const ExpenseFormScreen({this.initial, super.key});

  /// The expense being edited, or null when adding a new one.
  final Expense? initial;

  /// Checks the amount field. Public and static so it can be unit-tested.
  static String? validateAmount(String? value) {
    final String text = (value ?? '').replaceAll(',', '').trim();
    if (text.isEmpty) return 'Enter an amount';
    if (!RegExp(r'^\d+(\.\d+)?$').hasMatch(text)) {
      return 'Use digits, e.g. 850 or 850.50';
    }
    if (RegExp(r'\.\d{3,}$').hasMatch(text)) return 'At most 2 decimal places';
    final double amount = double.parse(text);
    if (amount <= 0) return 'The amount must be more than 0';
    if (amount >= 10000000) return 'That amount is too large';
    return null;
  }

  /// Checks the description (optional, but not too long).
  static String? validateDescription(String? value) =>
      (value ?? '').trim().length > 80 ? 'Keep it under 80 characters' : null;

  @override
  State<ExpenseFormScreen> createState() => _ExpenseFormScreenState();
}

class _ExpenseFormScreenState extends State<ExpenseFormScreen> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  late final TextEditingController _amount;
  late final TextEditingController _description;
  int? _categoryId;
  late PaymentMethod _payment;
  late bool _recurring;
  late DateTime _dateTime;
  late final LocationCapture _location;
  late final PhotoService _photos;
  String? _photoPath; // receipt shown in the form
  String? _newPhoto; // a photo taken in *this* form (not saved yet)
  bool _saved = false;
  bool _dirty = false; // has the user changed anything?
  bool _saving = false;

  bool get _isEditing => widget.initial != null;

  @override
  void initState() {
    super.initState();
    final Expense? e = widget.initial;
    // `read` (not watch) is allowed in initState: we only need the value once.
    final DateTime now = context.read<ExpenseProvider>().clock();
    _amount = TextEditingController(
      text: e == null ? '' : _plainNumber(e.amount),
    );
    _description = TextEditingController(text: e?.description ?? '');
    _categoryId = e?.categoryId;
    _payment = e?.paymentMethod ?? PaymentMethod.cash;
    _recurring = e?.isRecurring ?? false;
    _dateTime = e?.dateTime ?? now;
    _photoPath = e?.photoPath;
    _photos = context.read<PhotoService>();
    // New expenses: start the location lookup early (edits keep theirs).
    _location = LocationCapture(
      context.read<LocationService>(),
      enabled: e == null && context.read<SettingsProvider>().saveLocation,
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    _description.dispose();
    // Left without saving: the photo taken here is not used by anything.
    final String? orphan = _newPhoto;
    if (!_saved && orphan != null) unawaited(_photos.delete(orphan));
    super.dispose();
  }

  /// `85050` paisa → "850.50"; `85000` → "850" (for the text field).
  static String _plainNumber(Money m) => m.minor % 100 == 0
      ? '${m.minor ~/ 100}'
      : m.major.toStringAsFixed(2);

  void _changed(VoidCallback change) => setState(() {
    change();
    _dirty = true;
  });

  // ----------------------------------------------------- date & time ---

  Future<void> _pickDateTime() async {
    final DateTime now = context.read<ExpenseProvider>().clock();
    final DateTime? day = await showDatePicker(
      context: context,
      initialDate: _dateTime,
      firstDate: DateTime(2020),
      lastDate: now,
      helpText: 'When did you spend it?',
    );
    if (day == null || !mounted) return; // cancelled
    final TimeOfDay? time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_dateTime),
    );
    if (!mounted) return;
    final TimeOfDay t = time ?? TimeOfDay.fromDateTime(_dateTime);
    _changed(
      () => _dateTime = DateTime(day.year, day.month, day.day, t.hour, t.minute),
    );
  }

  // --------------------------------------------------------- receipt ---

  Future<void> _attachPhoto() async {
    final PhotoSource? source = await choosePhotoSource(context);
    if (source == null) return;
    final String? path = await _photos.takeReceipt(source);
    if (path == null || !mounted) return;
    final String? replaced = _newPhoto;
    _changed(() => _photoPath = _newPhoto = path);
    // Replacing a photo taken in this form: the first one is not needed.
    if (replaced != null) await _photos.delete(replaced);
  }

  void _detachPhoto() {
    final String? taken = _newPhoto;
    _changed(() => _photoPath = _newPhoto = null);
    if (taken != null) unawaited(_photos.delete(taken));
  }

  // ------------------------------------------------------- save/delete ---

  Future<void> _save() async {
    // validate() runs every field's validator and shows the red messages.
    if (!_formKey.currentState!.validate() || _saving) return;
    setState(() => _saving = true);

    final ExpenseProvider provider = context.read<ExpenseProvider>();
    final NavigatorState navigator = Navigator.of(context);
    final Money amount = Money.fromMajor(
      double.parse(_amount.text.replaceAll(',', '').trim()),
      currency: widget.initial?.amount.currency ?? provider.currency,
    );

    final Expense saved;
    final Expense? initial = widget.initial;
    if (initial == null) {
      final GeoPoint? at = await _location.result();
      saved = await provider.addDraft(
        ExpenseDraft(
          amount: amount,
          categoryId: _categoryId!,
          dateTime: _dateTime,
          description: _description.text,
          paymentMethod: _payment,
          isRecurring: _recurring,
          photoPath: _photoPath,
          lat: at?.lat,
          lng: at?.lng,
        ),
      );
    } else {
      saved = await provider.update(
        initial.copyWith(
          amount: amount,
          categoryId: _categoryId,
          dateTime: _dateTime,
          description: _description.text.trim(),
          paymentMethod: _payment,
          isRecurring: _recurring,
          photoPath: _photoPath,
          clearPhoto: _photoPath == null,
        ),
      );
      // The old receipt was replaced or removed: delete its file.
      final String? old = initial.photoPath;
      if (old != null && old != _photoPath) await _photos.delete(old);
    }
    _saved = true;
    _dirty = false;
    navigator.pop(saved); // ← the result goes back to whoever opened us
  }

  Future<void> _delete() async {
    final Expense expense = widget.initial!;
    final bool sure = await ExpenseActions.confirmDelete(context, expense);
    if (!sure || !mounted) return;
    final NavigatorState navigator = Navigator.of(context);
    await context.read<ExpenseProvider>().delete(expense);
    _dirty = false;
    navigator.pop(expense.copyWith(deleted: true));
  }

  /// Asks before throwing away unsaved changes (Back button / gesture).
  Future<void> _confirmDiscard() async {
    final bool? discard = await showDialog<bool>(
      context: context,
      builder: (BuildContext context) => AlertDialog(
        title: const Text('Discard changes?'),
        content: const Text('What you typed will be lost.'),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep editing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Discard'),
          ),
        ],
      ),
    );
    if (discard == true && mounted) Navigator.pop(context);
  }

  // ------------------------------------------------------------- build ---

  Widget _photoTile() {
    final String? path = _photoPath;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: path == null
          ? const Icon(Icons.receipt_long_outlined)
          : ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                width: 40,
                height: 40,
                child: ReceiptImage(path: path, height: 40),
              ),
            ),
      title: Text(path == null ? 'Receipt photo' : 'Receipt attached'),
      subtitle: path == null ? const Text('Optional') : null,
      trailing: path == null
          ? const Icon(Icons.add_a_photo_outlined)
          : IconButton(
              tooltip: 'Remove photo',
              icon: const Icon(Icons.close),
              onPressed: _detachPhoto,
            ),
      onTap: () => unawaited(_attachPhoto()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final List<Category> categories = context
        .watch<CategoryProvider>()
        .categories;
    final String currency =
        widget.initial?.amount.currency ??
        context.watch<ExpenseProvider>().currency;

    // PopScope intercepts "back": with unsaved changes we ask first.
    return PopScope<Object?>(
      canPop: !_dirty,
      onPopInvokedWithResult: (bool didPop, Object? result) {
        if (!didPop) unawaited(_confirmDiscard());
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isEditing ? 'Edit expense' : 'Add expense'),
          actions: <Widget>[
            if (_isEditing)
              IconButton(
                tooltip: 'Delete',
                icon: const Icon(Icons.delete_outline),
                onPressed: () => unawaited(_delete()),
              ),
          ],
        ),
        body: Center(
          // On tablets the form stays a comfortable width.
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Form(
              key: _formKey,
              // Before the first Save no field shows errors; after a failed
              // Save, each error disappears as soon as the user fixes it.
              autovalidateMode: AutovalidateMode.onUserInteractionIfError,
              // setState (not just `_dirty = true`): PopScope must be
              // rebuilt with canPop: false, or Back would skip the
              // "Discard changes?" question.
              onChanged: () {
                if (!_dirty) setState(() => _dirty = true);
              },
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: <Widget>[
                  TextFormField(
                    controller: _amount,
                    autofocus: !_isEditing,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    textInputAction: TextInputAction.next,
                    decoration: InputDecoration(
                      labelText: 'Amount',
                      prefixText: '${MoneyFormat.symbol(currency)} ',
                    ),
                    validator: ExpenseFormScreen.validateAmount,
                  ),
                  const SizedBox(height: 16),
                  TextFormField(
                    controller: _description,
                    textCapitalization: TextCapitalization.sentences,
                    textInputAction: TextInputAction.done,
                    maxLength: 80,
                    decoration: const InputDecoration(
                      labelText: 'What was it for? (optional)',
                      hintText: 'Lunch and coffee',
                    ),
                    validator: ExpenseFormScreen.validateDescription,
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<int>(
                    initialValue: _categoryId,
                    isExpanded: true, // long names shrink instead of overflowing
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: <DropdownMenuItem<int>>[
                      for (final Category c in categories)
                        DropdownMenuItem<int>(
                          value: c.id,
                          child: Row(
                            children: <Widget>[
                              Icon(
                                CategoryStyle.icon(c),
                                color: CategoryStyle.color(c),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  c.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    onChanged: (int? id) => _changed(() => _categoryId = id),
                    validator: (int? id) =>
                        id == null ? 'Choose a category' : null,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'Paid with',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                  // RadioGroup holds the selected value for all the Radio
                  // buttons inside it (only one can be selected).
                  RadioGroup<PaymentMethod>(
                    groupValue: _payment,
                    onChanged: (PaymentMethod? m) =>
                        _changed(() => _payment = m ?? _payment),
                    child: Wrap(
                      children: <Widget>[
                        for (final PaymentMethod m in PaymentMethod.values)
                          SizedBox(
                            width: 150,
                            child: RadioListTile<PaymentMethod>(
                              value: m,
                              title: Text(m.label),
                              contentPadding: EdgeInsets.zero,
                            ),
                          ),
                      ],
                    ),
                  ),
                  CheckboxListTile(
                    value: _recurring,
                    onChanged: (bool? v) =>
                        _changed(() => _recurring = v ?? false),
                    title: const Text('Repeats every month'),
                    subtitle: const Text('e.g. rent, internet, Netflix'),
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event),
                    title: const Text('Date and time'),
                    subtitle: Text(
                      DateFormat('EEE d MMM yyyy, h:mm a').format(_dateTime),
                    ),
                    trailing: const Icon(Icons.edit_calendar),
                    onTap: () => unawaited(_pickDateTime()),
                  ),
                  _photoTile(),
                  const SizedBox(height: 24),
                  FilledButton.icon(
                    onPressed: _saving ? null : () => unawaited(_save()),
                    icon: const Icon(Icons.check),
                    label: Text(_isEditing ? 'Save changes' : 'Save expense'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
