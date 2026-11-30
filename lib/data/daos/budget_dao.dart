import 'package:sqflite/sqflite.dart';

import '../../models/budget.dart';

/// Data Access Object for the `budget` table (one row per month).
class BudgetDao {
  /// Creates the DAO on [db] (a database or a transaction).
  const BudgetDao(this.db);

  /// Where the SQL runs.
  final DatabaseExecutor db;

  static const String _table = 'budget';

  /// The budget row for a month key like `2026-11`, or null.
  Future<Budget?> get(String month, {required String currency}) async {
    final List<Map<String, Object?>> rows = await db.query(
      _table,
      where: 'month = ?',
      whereArgs: <Object?>[month],
    );
    return rows.isEmpty ? null : Budget.fromMap(rows.first, currency: currency);
  }

  /// Inserts or overwrites the budget for its month ("upsert").
  Future<void> upsert(Budget budget) => db.insert(
    _table,
    budget.toMap(),
    conflictAlgorithm: ConflictAlgorithm.replace,
  );
}
