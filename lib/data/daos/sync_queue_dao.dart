import 'package:sqflite/sqflite.dart';

import '../../models/sync_operation.dart';

/// Data Access Object for the `sync_queue` table (offline change log).
class SyncQueueDao {
  /// Creates the DAO on [db] (a database or a transaction).
  const SyncQueueDao(this.db);

  /// Where the SQL runs.
  final DatabaseExecutor db;

  static const String _table = 'sync_queue';

  /// Adds a change to the end of the queue; returns its id.
  Future<int> enqueue(SyncOperation operation) =>
      db.insert(_table, operation.toMap()..remove('id'));

  /// Waiting changes, oldest first.
  Future<List<SyncOperation>> pending({int? limit}) async {
    final List<Map<String, Object?>> rows = await db.query(
      _table,
      orderBy: 'id',
      limit: limit,
    );
    return rows.map(SyncOperation.fromMap).toList();
  }

  /// Number of waiting changes (shown as a badge on the Sync screen).
  Future<int> count() async {
    final List<Map<String, Object?>> rows = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM sync_queue',
    );
    return rows.first['n']! as int;
  }

  /// Removes a change after the server accepted it.
  Future<int> remove(int id) =>
      db.delete(_table, where: 'id = ?', whereArgs: <Object?>[id]);

  /// Records a failed attempt so it can be retried and shown to the user.
  Future<int> markFailed(int id, String error) => db.rawUpdate(
    'UPDATE sync_queue SET attempts = attempts + 1, last_error = ? '
    'WHERE id = ?',
    <Object?>[error, id],
  );
}
