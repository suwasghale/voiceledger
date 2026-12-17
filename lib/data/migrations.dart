import 'package:sqflite/sqflite.dart';

import '../models/category.dart';
import 'seed_data.dart';

/// Versioned database schema.
///
/// The database file remembers its *version number*. When the app starts:
/// * a brand-new install runs every step from version 1 up to [latest]
///   (`onCreate`);
/// * an existing install on an older version runs only the missing steps
///   (`onUpgrade`), so users keep their data when the app is updated.
///
/// Rule: **never edit an old step** after it has been released – add a new
/// version instead (Phase 11 added version 2).
abstract final class Migrations {
  /// The newest schema version.
  static const int latest = 3;

  /// SQL statements for each version.
  static const Map<int, List<String>> steps = <int, List<String>>{
    1: _v1,
    2: _v2,
    3: [
      '''CREATE TABLE trip (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL CHECK(length(trim(name)) > 0),
        currency TEXT NOT NULL,
        advance INTEGER NOT NULL CHECK(advance >= 0)
      )''',
      '''CREATE TABLE trip_item (
        expense_id INTEGER PRIMARY KEY REFERENCES expense(id) ON DELETE CASCADE,
        trip_id INTEGER NOT NULL REFERENCES trip(id) ON DELETE CASCADE,
        personal INTEGER NOT NULL CHECK(personal IN (0,1))
      )''',
      'CREATE INDEX trip_items ON trip_item(trip_id)',
    ],
  };

  /// Called by sqflite when the database file does not exist yet.
  /// sqflite already wraps this in a transaction.
  static Future<void> onCreate(Database db, int version) async {
    await _runSteps(db, from: 0, to: version);
  }

  /// Called by sqflite when the file has an older version than [latest].
  static Future<void> onUpgrade(
    Database db,
    int oldVersion,
    int newVersion,
  ) async {
    await _runSteps(db, from: oldVersion, to: newVersion);
  }

  static Future<void> _runSteps(
    Database db, {
    required int from,
    required int to,
  }) async {
    // A Batch sends many statements to SQLite in one go (faster).
    final Batch batch = db.batch();
    for (int version = from + 1; version <= to; version++) {
      for (final String sql in steps[version] ?? const <String>[]) {
        batch.execute(sql);
      }
      if (version == 1) _seedCategories(batch);
    }
    await batch.commit(noResult: true);
  }

  static void _seedCategories(Batch batch) {
    for (final Category category in SeedData.categories) {
      batch.insert('category', category.toMap());
    }
  }

  // ---------------------------------------------------------------------
  // Version 2 (Phase 11, sync): expenses other users shared with me.
  // ALTER TABLE keeps every existing row; old rows get NULL = "mine".
  // ---------------------------------------------------------------------
  static const List<String> _v2 = <String>[
    'ALTER TABLE expense ADD COLUMN shared_from TEXT',
  ];

  // ---------------------------------------------------------------------
  // Version 1 – the initial schema (see docs/PHASE0_PLAN.md §b).
  // CHECK constraints make SQLite itself refuse impossible values.
  // ---------------------------------------------------------------------
  static const List<String> _v1 = <String>[
    '''
    CREATE TABLE category (
      id       INTEGER PRIMARY KEY AUTOINCREMENT,
      name     TEXT    NOT NULL UNIQUE COLLATE NOCASE,
      color    INTEGER NOT NULL,
      icon     TEXT    NOT NULL,
      keywords TEXT    NOT NULL DEFAULT ''
    )''',
    '''
    CREATE TABLE person (
      id        INTEGER PRIMARY KEY AUTOINCREMENT,
      uuid      TEXT    NOT NULL UNIQUE,
      name      TEXT    NOT NULL CHECK (length(trim(name)) > 0),
      phone     TEXT,
      email     TEXT,
      remote_id INTEGER
    )''',
    '''
    CREATE TABLE expense (
      id                INTEGER PRIMARY KEY AUTOINCREMENT,
      uuid              TEXT    NOT NULL UNIQUE,
      amount_minor      INTEGER NOT NULL CHECK (amount_minor > 0),
      currency          TEXT    NOT NULL DEFAULT 'NPR',
      description       TEXT    NOT NULL DEFAULT '',
      category_id       INTEGER NOT NULL
                        REFERENCES category(id) ON DELETE RESTRICT,
      paid_by_person_id INTEGER
                        REFERENCES person(id) ON DELETE SET NULL,
      payment_method    TEXT    NOT NULL DEFAULT 'cash',
      date_time         TEXT    NOT NULL,
      lat               REAL,
      lng               REAL,
      photo_path        TEXT,
      is_recurring      INTEGER NOT NULL DEFAULT 0 CHECK (is_recurring IN (0, 1)),
      created_at        TEXT    NOT NULL,
      updated_at        TEXT    NOT NULL,
      remote_id         INTEGER,
      deleted           INTEGER NOT NULL DEFAULT 0 CHECK (deleted IN (0, 1))
    )''',
    '''
    CREATE TABLE expense_split (
      expense_id  INTEGER NOT NULL REFERENCES expense(id) ON DELETE CASCADE,
      person_id   INTEGER NOT NULL REFERENCES person(id) ON DELETE RESTRICT,
      share_minor INTEGER NOT NULL CHECK (share_minor >= 0),
      settled     INTEGER NOT NULL DEFAULT 0 CHECK (settled IN (0, 1)),
      PRIMARY KEY (expense_id, person_id)
    )''',
    '''
    CREATE TABLE budget (
      month        TEXT    PRIMARY KEY CHECK (length(month) = 7),
      amount_minor INTEGER NOT NULL CHECK (amount_minor >= 0)
    )''',
    '''
    CREATE TABLE sync_queue (
      id         INTEGER PRIMARY KEY AUTOINCREMENT,
      entity     TEXT    NOT NULL CHECK (entity IN ('expense', 'person')),
      entity_id  INTEGER NOT NULL,
      op         TEXT    NOT NULL CHECK (op IN ('insert', 'update', 'delete')),
      created_at TEXT    NOT NULL,
      attempts   INTEGER NOT NULL DEFAULT 0,
      last_error TEXT
    )''',
    // Indices make the common queries fast (by date, by category, by person).
    'CREATE INDEX idx_expense_date ON expense(date_time)',
    'CREATE INDEX idx_expense_category ON expense(category_id)',
    'CREATE INDEX idx_expense_deleted_date ON expense(deleted, date_time)',
    'CREATE INDEX idx_split_person ON expense_split(person_id)',
    'CREATE INDEX idx_sync_created ON sync_queue(created_at)',
  ];
}
