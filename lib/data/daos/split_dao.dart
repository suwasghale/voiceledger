import 'package:sqflite/sqflite.dart';

import '../../models/expense_split.dart';

/// Data Access Object for the `expense_split` junction table.
class SplitDao {
  /// Creates the DAO on [db] (a database or a transaction).
  const SplitDao(this.db);

  /// Where the SQL runs.
  final DatabaseExecutor db;

  static const String _table = 'expense_split';

  /// All shares of one expense.
  Future<List<ExpenseSplit>> getForExpense(int expenseId) async {
    final List<Map<String, Object?>> rows = await db.query(
      _table,
      where: 'expense_id = ?',
      whereArgs: <Object?>[expenseId],
      orderBy: 'person_id',
    );
    return rows.map(ExpenseSplit.fromMap).toList();
  }

  /// All shares of one person, only for expenses that are not deleted.
  /// (A JOIN with `expense` lets us filter on the expense's columns.)
  Future<List<ExpenseSplit>> getForPerson(int personId) async {
    final List<Map<String, Object?>> rows = await db.rawQuery(
      'SELECT s.* FROM expense_split s '
      'JOIN expense e ON e.id = s.expense_id '
      'WHERE s.person_id = ? AND e.deleted = 0 '
      'ORDER BY e.date_time DESC',
      <Object?>[personId],
    );
    return rows.map(ExpenseSplit.fromMap).toList();
  }

  /// Replaces all shares of [expenseId] with [splits].
  Future<void> replaceForExpense(
    int expenseId,
    List<ExpenseSplit> splits,
  ) async {
    await db.delete(
      _table,
      where: 'expense_id = ?',
      whereArgs: <Object?>[expenseId],
    );
    for (final ExpenseSplit split in splits) {
      await db.insert(_table, split.copyWith(expenseId: expenseId).toMap());
    }
  }

  /// Marks one person's share as settled (or not); returns rows changed.
  Future<int> setSettled({
    required int expenseId,
    required int personId,
    required bool settled,
  }) => db.update(
    _table,
    <String, Object?>{'settled': settled ? 1 : 0},
    where: 'expense_id = ? AND person_id = ?',
    whereArgs: <Object?>[expenseId, personId],
  );

  /// Number of split rows that reference a person.
  Future<int> countForPerson(int personId) async {
    final List<Map<String, Object?>> rows = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM expense_split WHERE person_id = ?',
      <Object?>[personId],
    );
    return rows.first['n']! as int;
  }
}
