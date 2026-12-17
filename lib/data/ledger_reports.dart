import 'dart:convert';

import '../models/category.dart';
import '../models/expense.dart';
import '../models/money.dart';
import '../models/person.dart';
import '../providers/settings_provider.dart';
import '../utils/date_utils.dart';
import 'database_helper.dart';
import 'seed_data.dart';

/// Column names and values returned by SQLite.
typedef LedgerRow = Map<String, Object?>;

/// Export text fields safely even when opened in a spreadsheet.
String csv(Iterable<List<Object?>> lines) {
  String cell(Object? value) {
    String text = value?.toString() ?? '';
    if (value is String && RegExp(r'^\s*[=+@-]').hasMatch(text)) {
      text = "'$text";
    }
    return '"${text.replaceAll('"', '""')}"';
  }

  return '\uFEFF${lines.map((row) => row.map(cell).join(',')).join('\r\n')}\r\n';
}

/// Reads the full bill, the payer, and my part separately.
const _entries = '''
SELECT e.*, c.name AS category, p.name AS payer, t.name AS trip_name,
       i.trip_id, i.personal,
       CASE WHEN e.paid_by_person_id IS NULL THEN e.amount_minor - COALESCE(s.shares,0)
            ELSE COALESCE(s.shares,e.amount_minor) END AS mine
FROM expense e JOIN category c ON e.category_id=c.id
LEFT JOIN person p ON p.id=e.paid_by_person_id
LEFT JOIN (SELECT expense_id, SUM(share_minor) shares FROM expense_split GROUP BY expense_id) s ON s.expense_id=e.id
LEFT JOIN trip_item i ON i.expense_id=e.id
LEFT JOIN trip t ON i.trip_id=t.id
WHERE e.deleted=0
''';

/// A calendar week and the unsettled balances as of now.
typedef Recap = ({
  int paid,
  int mine,
  List<LedgerRow> categories,
  List<LedgerRow> balances,
});

/// Financial reporting and portable copies of local data.
class LedgerReports {
  /// Uses the app's existing SQLite connection.
  const LedgerReports(this._helper);
  final DatabaseHelper _helper;

  /// Aggregate in minor units and filter on local calendar boundaries.
  Future<Recap> week(DateTime monday, String currency) async {
    final db = await _helper.database;
    return db.transaction((txn) async {
      final categories = await txn.rawQuery(
        '''
        SELECT category, SUM(mine) AS mine,
        SUM(CASE WHEN paid_by_person_id IS NULL THEN amount_minor ELSE 0 END) AS paid
        FROM ($_entries) WHERE currency=? AND date_time>=? AND date_time<?
        GROUP BY category ORDER BY mine DESC''',
        [
          currency,
          DbDate.format(monday),
          DbDate.format(DateTime(monday.year, monday.month, monday.day + 7)),
        ],
      );
      final balances = await txn.rawQuery(
        '''
        SELECT p.name, SUM(CASE WHEN e.paid_by_person_id IS NULL THEN s.share_minor ELSE -s.share_minor END) AS net
        FROM expense_split s JOIN person p ON p.id=s.person_id JOIN expense e ON e.id=s.expense_id
        WHERE e.deleted=0 AND s.settled=0 AND e.currency=?
        GROUP BY p.id HAVING net<>0 ORDER BY net DESC''',
        [currency],
      );
      int total(String field) =>
          categories.fold<int>(0, (sum, row) => sum + (row[field]! as int));
      return (
        paid: total('paid'),
        mine: total('mine'),
        categories: categories,
        balances: balances,
      );
    });
  }

  /// Export all active expenses in their original currencies.
  Future<String> expensesCsv() async {
    final rows = await (await _helper.database).rawQuery(
      '$_entries ORDER BY e.date_time DESC',
    );
    return csv([
      [
        'Local date',
        'Description',
        'Category',
        'Currency',
        'Bill',
        'Paid by',
        'My share',
        'Payment method',
        'Trip',
        'Funding',
      ],
      for (final r in rows)
        [
          DbDate.parse(r['date_time']! as String).toIso8601String(),
          r['description'],
          r['category'],
          r['currency'],
          decimal(r['amount_minor']),
          r['payer'] ?? 'Me',
          decimal(r['mine']),
          r['payment_method'],
          r['trip_name'],
          funding(r),
        ],
    ]);
  }

  /// Exact decimal text without binary rounding.
  static String decimal(Object? value) =>
      Money(value! as int).toString().split(' ').last;

  /// Identifies whose money covered an expense.
  static String funding(LedgerRow row) => switch (row['personal']) {
    1 => 'Personal',
    0 => 'Advance',
    _ => '',
  };

  /// Create or correct an advance without changing assigned expenses.
  Future<void> saveTrip(String name, Money advance, {int? id}) async {
    final db = await _helper.database;
    final values = {
      'name': name.trim(),
      'advance': advance.minor,
      'currency': advance.currency,
    };
    if (id == null) {
      await db.insert('trip', values);
    } else {
      await db.update(
        'trip',
        values,
        where: 'id=? AND currency=?',
        whereArgs: [id, advance.currency],
      );
    }
  }

  /// Trips are kept across currency changes.
  Future<List<LedgerRow>> trips() async =>
      (await _helper.database).query('trip', orderBy: 'id DESC');

  /// Unassigned purchases paid by this guide, or a single trip's entries.
  Future<List<LedgerRow>> entries(String currency, {int? trip}) async {
    final db = await _helper.database;
    return db.rawQuery(
      trip == null
          ? '$_entries AND i.trip_id IS NULL AND e.paid_by_person_id IS NULL AND e.currency=? ORDER BY e.date_time DESC'
          : '$_entries AND i.trip_id=? ORDER BY e.date_time DESC',
      [trip ?? currency],
    );
  }

  /// Null removes the association without deleting the underlying expense.
  Future<void> assign(int trip, int expense, bool? personal) async {
    final db = await _helper.database;
    if (personal == null) {
      await db.delete(
        'trip_item',
        where: 'trip_id=? AND expense_id=?',
        whereArgs: [trip, expense],
      );
      return;
    }
    await db.transaction((txn) async {
      final rows = await txn.rawQuery(
        '''SELECT e.id FROM expense e JOIN trip t ON t.currency=e.currency
        WHERE t.id=? AND e.id=? AND e.deleted=0 AND e.paid_by_person_id IS NULL''',
        [trip, expense],
      );
      if (rows.isEmpty) {
        throw const FormatException('Check currency and payer.');
      }
      final updated = await txn.update(
        'trip_item',
        {'personal': personal ? 1 : 0},
        where: 'expense_id=? AND trip_id=?',
        whereArgs: [expense, trip],
      );
      if (updated == 0) {
        await txn.insert('trip_item', {
          'expense_id': expense,
          'trip_id': trip,
          'personal': personal ? 1 : 0,
        });
      }
    });
  }

  static const _tables = [
    'category',
    'person',
    'expense',
    'expense_split',
    'budget',
    'trip',
    'trip_item',
  ];

  /// Portable data only. Omit authentication, local paths and deleted records.
  Future<String> backup(String currency) async {
    final db = await _helper.database;
    return db.transaction((txn) async {
      final data = <String, Object?>{
        'format': 'voiceledger-1',
        'currency': currency,
      };
      for (final table in _tables) {
        final where = switch (table) {
          'expense' => 'deleted=0',
          'expense_split' || 'trip_item' =>
            'expense_id IN (SELECT id FROM expense WHERE deleted=0)',
          _ => null,
        };
        data[table] = [
          for (final row in await txn.query(table, where: where))
            Map.of(row)
              ..remove('remote_id')
              ..remove('photo_path'),
        ];
      }
      return jsonEncode(data);
    });
  }

  /// Restore only into an empty ledger. Any invalid row rolls back the import.
  Future<String> restore(String source) async {
    final data = jsonDecode(source) as LedgerRow;
    if (data['format'] != 'voiceledger-1' ||
        !SettingsProvider.currencies.contains(data['currency'])) {
      throw const FormatException('Unknown backup');
    }
    final db = await _helper.database;
    return db.transaction((txn) async {
      for (final table in [
        'person',
        'expense',
        'budget',
        'trip',
        'sync_queue',
      ]) {
        if ((await txn.query(table, limit: 1)).isNotEmpty) {
          throw StateError('Restore requires an empty ledger.');
        }
      }
      final current = (await txn.query(
        'category',
        orderBy: 'id',
      )).map(Category.fromMap).toList();
      if (current.length != SeedData.categories.length) {
        throw StateError('Custom categories');
      }
      for (int i = 0; i < current.length; i++) {
        if (current[i].name != SeedData.categories[i].name ||
            current[i].keywords.join(',') !=
                SeedData.categories[i].keywords.join(',')) {
          throw StateError('Custom categories');
        }
      }
      await txn.delete('category');
      for (final table in _tables) {
        final columns =
            (await txn.rawQuery('PRAGMA table_info($table)'))
                .map((r) => r['name'])
                .toSet()
              ..removeAll(['remote_id', 'photo_path']);
        for (final row in (data[table]! as List<Object?>).cast<LedgerRow>()) {
          if (row.length != columns.length || !columns.containsAll(row.keys)) {
            throw const FormatException('Invalid fields');
          }
          if (table == 'category') Category.fromMap(row);
          if (table == 'person') Person.fromMap(row);
          if (table == 'expense') {
            final expense = Expense.fromMap(row);
            if (expense.deleted || expense.id == null) {
              throw const FormatException('Invalid expense');
            }
          }
          for (final key in [
            'id',
            'amount_minor',
            'advance',
            'share_minor',
            'color',
            'expense_id',
            'trip_id',
            'person_id',
            'personal',
            'settled',
          ]) {
            if (row.containsKey(key) && row[key] is! int) {
              throw const FormatException('Invalid number');
            }
          }
          if (row.containsKey('currency') &&
              !SettingsProvider.currencies.contains(row['currency'])) {
            throw const FormatException('Invalid currency');
          }
          await txn.insert(table, row);
        }
      }
      if ((await txn.query('category', where: "name='Other'")).isEmpty) {
        throw const FormatException('Missing categories');
      }
      if ((await txn.rawQuery(
        'SELECT id FROM ($_entries) WHERE mine<0 LIMIT 1',
      )).isNotEmpty) {
        throw const FormatException('Invalid shares');
      }
      return data['currency']! as String;
    });
  }
}

/// Closing figures in the trip's currency, expressed in minor units.
class TripReport {
  /// Uses each linked bill once, including the full amount of split bills.
  TripReport(this.trip, this.rows) {
    for (final row in rows) {
      if (row['currency'] != trip['currency'] ||
          row['paid_by_person_id'] != null) {
        throw const FormatException('Check payer and currency');
      }
      final amount = row['amount_minor']! as int;
      if (row['personal'] == 1) {
        personal += amount;
      } else {
        spent += amount;
      }
    }
  }

  /// Trip metadata.
  final LedgerRow trip;

  /// Active purchases.
  final List<LedgerRow> rows;

  /// Paid from the advance.
  int spent = 0;

  /// Paid out of pocket.
  int personal = 0;

  /// Money to hand back before reimbursement.
  int get remaining => (trip['advance']! as int) - spent;

  /// Positive means the agency owes the guide.
  int get net => personal - remaining;

  /// Itemised statement with references to the bundled images.
  String statement() => csv([
    ['Trip', trip['name'], trip['currency']],
    ['Advance', LedgerReports.decimal(trip['advance'])],
    ['Spent from advance', LedgerReports.decimal(spent)],
    ['Unused advance', LedgerReports.decimal(remaining)],
    ['Out of pocket', LedgerReports.decimal(personal)],
    [
      net < 0 ? 'Guide returns' : 'Agency pays guide',
      LedgerReports.decimal(net.abs()),
    ],
    [],
    ['Local date', 'Description', 'Category', 'Source', 'Amount', 'Receipt'],
    for (final r in rows)
      [
        DbDate.parse(r['date_time']! as String).toIso8601String(),
        r['description'],
        r['category'],
        LedgerReports.funding(r),
        LedgerReports.decimal(r['amount_minor']),
        if (r['photo_path'] != null) receiptName(r) else '',
      ],
  ]);

  /// Use a generated name, never the private path.
  String receiptName(LedgerRow row) =>
      'receipt-${row['id']}.${(row['photo_path']! as String).split('.').last.replaceAll(RegExp('[^a-zA-Z0-9]'), '')}';
}
