import 'package:sqflite/sqflite.dart';

import '../../models/expense.dart';
import '../../utils/date_utils.dart';
import '../expense_query.dart';

/// Data Access Object for the `expense` table.
class ExpenseDao {
  /// Creates the DAO on [db] (a database or a transaction).
  const ExpenseDao(this.db);

  /// Where the SQL runs.
  final DatabaseExecutor db;

  static const String _table = 'expense';

  /// Inserts and returns the new id.
  Future<int> insert(Expense expense) =>
      db.insert(_table, expense.toMap()..remove('id'));

  /// Updates every column of an existing row; returns rows changed.
  Future<int> update(Expense expense) => db.update(
    _table,
    expense.toMap()..remove('id'),
    where: 'id = ?',
    whereArgs: <Object?>[expense.id],
  );

  /// One expense by id (deleted ones included), or null.
  Future<Expense?> getById(int id) async {
    final List<Map<String, Object?>> rows = await db.query(
      _table,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    return rows.isEmpty ? null : Expense.fromMap(rows.first);
  }

  /// One expense by its UUID, or null (used when merging server data).
  Future<Expense?> getByUuid(String uuid) async {
    final List<Map<String, Object?>> rows = await db.query(
      _table,
      where: 'uuid = ?',
      whereArgs: <Object?>[uuid],
    );
    return rows.isEmpty ? null : Expense.fromMap(rows.first);
  }

  /// Expenses matching [query], newest first.
  ///
  /// The WHERE clause is built from small pieces so that only the filters
  /// that were actually set are used. Values always go through `?`
  /// placeholders, never pasted into the SQL text.
  Future<List<Expense>> query(ExpenseQuery query) async {
    final List<String> where = <String>[];
    final List<Object?> args = <Object?>[];

    if (!query.includeDeleted) where.add('deleted = 0');
    if (query.from != null) {
      where.add('date_time >= ?');
      args.add(DbDate.format(query.from!));
    }
    if (query.to != null) {
      where.add('date_time < ?');
      args.add(DbDate.format(query.to!));
    }
    if (query.categoryId != null) {
      where.add('category_id = ?');
      args.add(query.categoryId);
    }
    final String search = query.search?.trim() ?? '';
    if (search.isNotEmpty) {
      // In LIKE, % and _ are wildcards. Escape them so searching for "50%"
      // finds the text "50%" instead of "50 followed by anything".
      final String escaped = search
          .replaceAll(r'\', r'\\')
          .replaceAll('%', r'\%')
          .replaceAll('_', r'\_');
      where.add(r"description LIKE ? ESCAPE '\'"); // ignores ASCII case
      args.add('%$escaped%');
    }

    final List<Map<String, Object?>> rows = await db.query(
      _table,
      where: where.isEmpty ? null : where.join(' AND '),
      whereArgs: args,
      orderBy: 'date_time DESC, id DESC',
      limit: query.limit,
    );
    return rows.map(Expense.fromMap).toList();
  }

  /// Sets or clears the soft-delete flag; returns rows changed.
  Future<int> setDeleted(
    int id, {
    required bool deleted,
    required DateTime updatedAt,
  }) => db.update(
    _table,
    <String, Object?>{
      'deleted': deleted ? 1 : 0,
      'updated_at': DbDate.format(updatedAt),
    },
    where: 'id = ?',
    whereArgs: <Object?>[id],
  );

  /// Total spent (minor units) from [from] (inclusive) to [to] (exclusive),
  /// not counting deleted expenses. Uses SQL `SUM`, so SQLite does the
  /// adding instead of loading every row into Dart.
  /// Only expenses in [currency] are added (rupees and dollars cannot be
  /// added together).
  Future<int> sumMinor({
    required DateTime from,
    required DateTime to,
    required String currency,
  }) async {
    final List<Map<String, Object?>> rows = await db.rawQuery(
      'SELECT COALESCE(SUM(amount_minor), 0) AS total FROM expense '
      'WHERE deleted = 0 AND date_time >= ? AND date_time < ? '
      'AND currency = ?',
      <Object?>[DbDate.format(from), DbDate.format(to), currency],
    );
    return rows.first['total']! as int;
  }

  /// Total per category id between [from] and [to] (GROUP BY), in
  /// [currency] only.
  Future<Map<int, int>> totalsByCategory({
    required DateTime from,
    required DateTime to,
    required String currency,
  }) async {
    final List<Map<String, Object?>> rows = await db.rawQuery(
      'SELECT category_id, SUM(amount_minor) AS total FROM expense '
      'WHERE deleted = 0 AND date_time >= ? AND date_time < ? '
      'AND currency = ? GROUP BY category_id',
      <Object?>[DbDate.format(from), DbDate.format(to), currency],
    );
    return <int, int>{
      for (final Map<String, Object?> row in rows)
        row['category_id']! as int: row['total']! as int,
    };
  }

  /// Number of expenses (deleted ones included) that use a category.
  Future<int> countForCategory(int categoryId) async {
    final List<Map<String, Object?>> rows = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM expense WHERE category_id = ?',
      <Object?>[categoryId],
    );
    return rows.first['n']! as int;
  }
}
