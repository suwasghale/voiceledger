import 'package:sqflite/sqflite.dart';

import '../../models/person.dart';

/// Data Access Object for the `person` table.
class PersonDao {
  /// Creates the DAO on [db] (a database or a transaction).
  const PersonDao(this.db);

  /// Where the SQL runs.
  final DatabaseExecutor db;

  static const String _table = 'person';

  /// Everyone, alphabetically (case-insensitive).
  Future<List<Person>> getAll() async {
    final List<Map<String, Object?>> rows = await db.query(
      _table,
      orderBy: 'name COLLATE NOCASE',
    );
    return rows.map(Person.fromMap).toList();
  }

  /// One person by UUID, or null (used when merging server data).
  Future<Person?> getByUuid(String uuid) async {
    final List<Map<String, Object?>> rows = await db.query(
      _table,
      where: 'uuid = ?',
      whereArgs: <Object?>[uuid],
    );
    return rows.isEmpty ? null : Person.fromMap(rows.first);
  }

  /// One person, or null.
  Future<Person?> getById(int id) async {
    final List<Map<String, Object?>> rows = await db.query(
      _table,
      where: 'id = ?',
      whereArgs: <Object?>[id],
    );
    return rows.isEmpty ? null : Person.fromMap(rows.first);
  }

  /// First person whose name matches (case-insensitive), or null.
  /// Used when the voice parser hears "split with Aarav".
  Future<Person?> getByName(String name) async {
    final List<Map<String, Object?>> rows = await db.query(
      _table,
      where: 'name = ? COLLATE NOCASE',
      whereArgs: <Object?>[name.trim()],
      limit: 1,
    );
    return rows.isEmpty ? null : Person.fromMap(rows.first);
  }

  /// Inserts and returns the new id.
  Future<int> insert(Person person) =>
      db.insert(_table, person.toMap()..remove('id'));

  /// Updates an existing row; returns rows changed.
  Future<int> update(Person person) => db.update(
    _table,
    person.toMap()..remove('id'),
    where: 'id = ?',
    whereArgs: <Object?>[person.id],
  );

  /// Deletes a row; returns rows deleted.
  Future<int> delete(int id) =>
      db.delete(_table, where: 'id = ?', whereArgs: <Object?>[id]);
}
