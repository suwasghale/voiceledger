import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'migrations.dart';

/// Opens (and creates or upgrades) the app's SQLite database.
///
/// The app creates **one** DatabaseHelper at start-up and shares it, so
/// there is only one connection. Tests pass an in-memory database factory
/// instead of the real one, so they run on the laptop.
class DatabaseHelper {
  /// Creates a helper.
  ///
  /// * [factory] – which SQLite engine to use (default: the phone's).
  /// * [path] – full file path; default is `<databases folder>/voiceledger.db`.
  ///   Tests use `inMemoryDatabasePath`.
  ///
  /// (`this._path` is a *private named parameter*: callers write `path:`,
  /// and Dart stores the value straight into the private field `_path`.)
  DatabaseHelper({DatabaseFactory? factory, this._path})
    : _factory = factory ?? databaseFactory;

  /// File name of the database on the phone.
  static const String fileName = 'voiceledger.db';

  final DatabaseFactory _factory;
  final String? _path;

  // We keep the *Future*, not the Database: if two parts of the app ask for
  // the database at the same moment, both wait for the same opening
  // instead of opening it twice.
  Future<Database>? _opening;

  /// The open database. Opens it on first use (later calls reuse it).
  Future<Database> get database => _opening ??= _open();

  Future<Database> _open() async {
    final String path =
        _path ?? p.join(await _factory.getDatabasesPath(), fileName);
    return _factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: Migrations.latest,
        // onConfigure runs every time the database is opened, *before*
        // onCreate/onUpgrade. SQLite turns foreign keys OFF by default, so
        // without this line ON DELETE CASCADE/RESTRICT would be ignored.
        onConfigure: (Database db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: Migrations.onCreate,
        onUpgrade: Migrations.onUpgrade,
      ),
    );
  }

  /// Closes the connection (used by tests and when the app shuts down).
  Future<void> close() async {
    final Future<Database>? opening = _opening;
    _opening = null;
    if (opening != null) await (await opening).close();
  }
}
