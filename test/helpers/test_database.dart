import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:voiceledger/data/database_helper.dart';

/// A fixed "now" used by tests: Monday 30 November 2026, 10:00 local time.
final DateTime testNow = DateTime(2026, 11, 30, 10);

/// Opens a brand-new, empty **in-memory** database for one test.
///
/// `sqflite_common_ffi` runs the real SQLite engine on the laptop, so the
/// schema, foreign keys and CHECK constraints behave exactly as on a phone.
/// Pass [path] to use a real file instead (to test re-opening).
DatabaseHelper newTestDatabase({String? path}) {
  sqfliteFfiInit();
  return DatabaseHelper(
    factory: databaseFactoryFfiNoIsolate,
    path: path ?? inMemoryDatabasePath,
  );
}
