import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../data/app_repositories.dart';
import '../data/ledger_reports.dart';
import '../models/expense.dart';
import '../models/money.dart';
import '../providers/budget_provider.dart';
import '../providers/category_provider.dart';
import '../providers/expense_provider.dart';
import '../providers/settings_provider.dart';
import '../utils/date_utils.dart';
import '../utils/money_format.dart';
import 'expense_form/open_expense_form.dart';

const _documents = MethodChannel('voiceledger/ledger');

/// Weekly spending, guide statements and portable files.
class ReportsScreen extends StatefulWidget {
  /// Opens at the current week.
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late final _reports = LedgerReports(
    context.read<AppRepositories>().database!,
  );
  late final _settings = context.read<SettingsProvider>();
  late final _today = context.read<ExpenseProvider>().clock();
  late DateTime _start = DateTime(
    _today.year,
    _today.month,
    _today.day - _today.weekday + 1,
  );
  late Future<Recap> _week = _reports.week(_start, _settings.currency);
  late Future<List<LedgerRow>> _trips = _reports.trips();
  bool _busy = false;

  void _refresh([int days = 0]) {
    setState(() {
      _start = DateTime(_start.year, _start.month, _start.day + days);
      _week = _reports.week(_start, _settings.currency);
      _trips = _reports.trips();
    });
  }

  Future<void> _edit([LedgerRow? trip]) async {
    final currency = trip?['currency'] as String? ?? _settings.currency;
    final result = await showDialog<(String, Money)>(
      context: context,
      builder: (_) => _TripDialog(trip, currency),
    );
    if (result == null || !mounted) return;
    try {
      await _reports.saveTrip(result.$1, result.$2, id: trip?['id'] as int?);
    } on Object {
      if (mounted) {
        _message(context, 'Could not save the trip. Check available storage.');
      }
      return;
    }
    if (mounted) _refresh();
  }

  Future<void> _document(String action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (action == 'restore') {
        final source = await _documents.invokeMethod<String>('restore');
        if (source == null || !mounted) return;
        final expenses = context.read<ExpenseProvider>();
        final budgets = context.read<BudgetProvider>();
        final categories = context.read<CategoryProvider>();
        final currency = await _reports.restore(source);
        await _settings.setCurrency(currency);
        await categories.load();
        await budgets.load();
        await expenses.reloadAfterSync();
        if (mounted) _refresh();
      } else {
        final backup = action == 'backup';
        final text = backup
            ? await _reports.backup(_settings.currency)
            : await _reports.expensesCsv();
        if (backup && text.length > 16 * 1024 * 1024) {
          throw const FormatException('Backup too large');
        }
        final saved = await _documents.invokeMethod<bool>('save', {
          'type': backup ? 'application/json' : 'text/csv',
          'name': backup ? 'voiceledger.json' : 'expenses.csv',
          'text': text,
        });
        if (saved != true) return;
      }
      if (mounted) {
        _message(
          context,
          action == 'restore' ? 'Ledger restored' : 'File saved',
        );
      }
    } on StateError {
      if (mounted) _message(context, 'Restore requires a fresh, empty ledger.');
    } on Object {
      if (mounted) {
        _message(
          context,
          'Could not complete the file operation. Check the file and storage space.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final fmt = DateFormat('d MMM');
    final end = DateTime(_start.year, _start.month, _start.day + 6);
    String amount(Object? value) =>
        MoneyFormat.format(Money(value! as int, currency: _settings.currency));
    return Scaffold(
      appBar: AppBar(title: const Text('Reports & trips')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              IconButton(
                tooltip: 'Previous week',
                onPressed: () => _refresh(-7),
                icon: const Icon(Icons.chevron_left),
              ),
              Expanded(
                child: Text(
                  '${fmt.format(_start)} – ${fmt.format(end)} ${end.year}',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton(
                tooltip: 'Next week',
                onPressed: end.isBefore(CalendarUtils.startOfDay(_today))
                    ? () => _refresh(7)
                    : null,
                icon: const Icon(Icons.chevron_right),
              ),
            ],
          ),
          FutureBuilder(
            future: _week,
            builder: (context, snapshot) {
              if (snapshot.hasError) {
                return const Text('Could not load this week.');
              }
              final data = snapshot.data;
              if (data == null) return const LinearProgressIndicator();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    child: Column(
                      children: [
                        _line('My share', amount(data.mine)),
                        _line('Bills I paid', amount(data.paid)),
                      ],
                    ),
                  ),
                  if (data.categories.isEmpty)
                    const ListTile(title: Text('No expenses this week')),
                  for (final row in data.categories)
                    _line('${row['category']}', amount(row['mine'])),
                  const Divider(),
                  Text(
                    'Outstanding today · all dates',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  if (data.balances.isEmpty)
                    const ListTile(title: Text('All settled')),
                  for (final row in data.balances)
                    _line(
                      (row['net']! as int) > 0
                          ? '${row['name']} owes me'
                          : 'I owe ${row['name']}',
                      amount((row['net']! as int).abs()),
                    ),
                ],
              );
            },
          ),
          const Divider(),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Guide trips'),
            trailing: TextButton.icon(
              onPressed: () => _edit(),
              icon: const Icon(Icons.add),
              label: const Text('New trip'),
            ),
          ),
          FutureBuilder(
            future: _trips,
            builder: (context, snapshot) {
              if (snapshot.hasError) return const Text('Could not load trips.');
              return Column(
                children: [
                  for (final trip in snapshot.data ?? <LedgerRow>[])
                    ListTile(
                      leading: const Icon(Icons.hiking),
                      title: Text('${trip['name']}'),
                      subtitle: Text(
                        'Advance · ${trip['currency']} ${LedgerReports.decimal(trip['advance'])}',
                      ),
                      trailing: IconButton(
                        tooltip: 'Edit trip',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () => _edit(trip),
                      ),
                      onTap: () async {
                        await Navigator.push<void>(
                          context,
                          MaterialPageRoute(
                            builder: (_) => _TripScreen(_reports, trip),
                          ),
                        );
                        if (mounted) _refresh();
                      },
                    ),
                ],
              );
            },
          ),
          const Divider(),
          Text('Files', style: Theme.of(context).textTheme.titleMedium),
          const Text(
            'Keep exported files private. Backups include contacts, saved locations, monthly budgets and trips. Photos, login details and app preferences are excluded. Restore on a fresh installation only.',
          ),
          if (_busy) const LinearProgressIndicator(),
          for (final option in const {
            'csv': 'Export expenses as CSV',
            'backup': 'Save ledger backup',
            'restore': 'Restore backup',
          }.entries)
            ListTile(
              enabled: !_busy,
              leading: Icon(
                option.key == 'restore' ? Icons.restore : Icons.save_alt,
              ),
              title: Text(option.value),
              onTap: () => _document(option.key),
            ),
        ],
      ),
    );
  }
}

Widget _line(String label, String value) => Padding(
  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
  child: Row(
    children: [
      Expanded(child: Text(label)),
      const SizedBox(width: 8),
      Flexible(
        child: Text(
          value,
          textAlign: TextAlign.end,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
      ),
    ],
  ),
);
void _message(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));

class _TripDialog extends StatefulWidget {
  const _TripDialog(this.trip, this.currency);
  final LedgerRow? trip;
  final String currency;
  @override
  State<_TripDialog> createState() => _TripDialogState();
}

class _TripDialogState extends State<_TripDialog> {
  final _form = GlobalKey<FormState>();
  late String _name = widget.trip?['name'] as String? ?? '';
  late String _amount = LedgerReports.decimal(widget.trip?['advance'] ?? 0);
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.trip == null ? 'New trip' : 'Edit trip'),
    content: SingleChildScrollView(
      child: Form(
        key: _form,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              initialValue: _name,
              decoration: const InputDecoration(labelText: 'Trip name'),
              validator: (v) => v!.trim().isEmpty ? 'Enter a name' : null,
              onChanged: (v) => _name = v,
            ),
            TextFormField(
              initialValue: _amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Advance (${widget.currency})',
              ),
              validator: (v) => RegExp(r'^\d{1,10}(\.\d{1,2})?$').hasMatch(v!)
                  ? null
                  : 'Enter 0 or a positive amount',
              onChanged: (v) => _amount = v,
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (_form.currentState!.validate()) {
            Navigator.pop(context, (
              _name,
              Money.fromMajor(double.parse(_amount), currency: widget.currency),
            ));
          }
        },
        child: const Text('Save'),
      ),
    ],
  );
}

class _TripScreen extends StatefulWidget {
  const _TripScreen(this.reports, this.trip);
  final LedgerReports reports;
  final LedgerRow trip;
  @override
  State<_TripScreen> createState() => _TripScreenState();
}

class _TripScreenState extends State<_TripScreen> {
  int get _id => widget.trip['id']! as int;
  String get _currency => widget.trip['currency']! as String;
  String _money(int minor) =>
      MoneyFormat.format(Money(minor, currency: _currency));
  Future<List<LedgerRow>> _load() =>
      widget.reports.entries(_currency, trip: _id);
  late Future<List<LedgerRow>> _rows = _load();

  Future<void> _pick() async {
    final options = await widget.reports.entries(_currency);
    if (!mounted) return;
    final row = await showModalBottomSheet<LedgerRow>(
      context: context,
      showDragHandle: true,
      builder: (context) => options.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                'Log an expense paid by you in $_currency first. Each expense can belong to one trip.',
              ),
            )
          : ListView.builder(
              itemCount: options.length,
              itemBuilder: (_, i) =>
                  _tile(options[i], () => Navigator.pop(context, options[i])),
            ),
    );
    if (row != null && mounted) await _fund(row);
  }

  Future<void> _fund(LedgerRow row) async {
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('How was it paid?'),
        children: [
          for (final label in [
            'Advance',
            'Personal',
            if (row['trip_id'] != null) 'Remove from trip',
          ])
            SimpleDialogOption(
              onPressed: () => Navigator.pop(context, label),
              child: Text(label),
            ),
        ],
      ),
    );
    if (choice == null) return;
    try {
      await widget.reports.assign(
        _id,
        row['id']! as int,
        choice == 'Remove from trip' ? null : choice == 'Personal',
      );
      if (mounted) {
        setState(() {
          _rows = _load();
        });
      }
    } on Object {
      if (mounted) _message(context, 'Could not update this expense.');
    }
  }

  Widget _tile(LedgerRow row, VoidCallback tap) {
    final expense = Expense.fromMap(row);
    return ListTile(
      onTap: tap,
      title: Text(
        expense.description.isEmpty
            ? '${row['category']}'
            : expense.description,
      ),
      subtitle: Text(
        '${DateFormat('d MMM yyyy').format(expense.dateTime)}  ${LedgerReports.funding(row)}  ${expense.photoPath == null ? '' : '• Receipt'}',
      ),
      trailing: Text(MoneyFormat.format(expense.amount)),
    );
  }

  Future<void> _export(TripReport report) async {
    try {
      final saved = await _documents.invokeMethod<bool>('save', {
        'type': 'application/zip',
        'name': 'trip-$_id.zip',
        'text': report.statement(),
        'photos': {
          for (final row in report.rows)
            if (row['photo_path'] != null)
              report.receiptName(row): row['photo_path'],
        },
      });
      if (saved == true && mounted) {
        _message(context, 'Statement and receipts saved');
      }
    } on PlatformException {
      if (mounted) {
        _message(context, 'Export failed. Check attached photos and storage.');
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text('${widget.trip['name']}')),
    body: FutureBuilder(
      future: _rows,
      builder: (context, snapshot) {
        if (snapshot.hasError) return const Text('Could not load expenses.');
        final rows = snapshot.data;
        if (rows == null) {
          return const Center(child: CircularProgressIndicator());
        }
        final valid = rows.every(
          (r) => r['currency'] == _currency && r['paid_by_person_id'] == null,
        );
        final report = valid ? TripReport(widget.trip, rows) : null;
        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (report != null) ...[
              Card(
                child: Column(
                  children: [
                    _line('Advance', _money(widget.trip['advance']! as int)),
                    _line('From advance', _money(report.spent)),
                    _line('Unused advance', _money(report.remaining)),
                    _line('Out of pocket', _money(report.personal)),
                    _line(
                      report.net < 0 ? 'Guide returns' : 'Agency pays guide',
                      _money(report.net.abs()),
                    ),
                  ],
                ),
              ),
              if (report.remaining < 0)
                const Text(
                  'Advance exceeded. Check which purchases were paid personally.',
                ),
              OutlinedButton.icon(
                onPressed: report.remaining < 0 ? null : () => _export(report),
                icon: const Icon(Icons.save_alt),
                label: const Text('Save statement & receipts (.zip)'),
              ),
            ] else
              const Text(
                'Remove purchases with a different currency or payer before exporting.',
              ),
            FilledButton.icon(
              onPressed: _pick,
              icon: const Icon(Icons.add),
              label: const Text('Link an expense'),
            ),
            const Text(
              'Use the full bill for each purchase. Tap to change funding or unlink. Long press to edit or attach a receipt.',
            ),
            for (final row in rows)
              GestureDetector(
                onLongPress: () async {
                  await openEditExpense(context, Expense.fromMap(row));
                  if (mounted) {
                    setState(() {
                      _rows = _load();
                    });
                  }
                },
                child: _tile(row, () => _fund(row)),
              ),
          ],
        );
      },
    ),
  );
}
