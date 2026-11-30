import 'package:sqflite/sqflite.dart';

import '../../models/category.dart';

/// Data Access Object for the `category` table: only SQL, no business rules.
///
/// Every DAO takes a [DatabaseExecutor], which is either the whole
/// `Database` or a `Transaction`. That lets a repository use several DAOs
/// inside **one** transaction (all succeed or all are undone).
class CategoryDao {
  /// Creates the DAO on [db] (a database or a transaction).
  const CategoryDao(this.db);

  /// Where the SQL runs.
  final DatabaseExecutor db;

  static const String _table = 'category';

  /// All categories ordered by id (the seed order).
  Future<List<Category>> getAll() async {
    final List<Map<String, Object?>> rows = await db.query(
      _table,
      orderBy: 'id',
    );
    return rows.map(Category.fromMap).toList();
  }

  /// One category, or null if the id does not exist.
  Future<Category?> getById(int id) async {
    final List<Map<String, Object?>> rows = await db.query(
      _table,
      where: 'id = ?', // `?` placeholders prevent SQL injection
      whereArgs: <Object?>[id],
    );
    return rows.isEmpty ? null : Category.fromMap(rows.first);
  }

  /// Finds a category by name, ignoring upper/lower case.
  Future<Category?> getByName(String name) async {
    final List<Map<String, Object?>> rows = await db.query(
      _table,
      where: 'name = ? COLLATE NOCASE',
      whereArgs: <Object?>[name.trim()],
    );
    return rows.isEmpty ? null : Category.fromMap(rows.first);
  }

  /// Inserts and returns the new id.
  Future<int> insert(Category category) =>
      db.insert(_table, category.toMap()..remove('id'));

  /// Updates an existing row; returns the number of rows changed (0 or 1).
  Future<int> update(Category category) => db.update(
    _table,
    category.toMap()..remove('id'),
    where: 'id = ?',
    whereArgs: <Object?>[category.id],
  );

  /// Deletes a row; returns the number of rows deleted (0 or 1).
  Future<int> delete(int id) =>
      db.delete(_table, where: 'id = ?', whereArgs: <Object?>[id]);
}
