import 'package:sqflite/sqflite.dart';

import '../../models/person.dart';
import '../../models/sync_operation.dart';
import '../../utils/clock.dart';
import '../../utils/id_generator.dart';
import '../daos/person_dao.dart';
import '../daos/split_dao.dart';
import '../daos/sync_queue_dao.dart';
import '../data_exceptions.dart';
import '../database_helper.dart';
import 'person_repository.dart';

/// [PersonRepository] stored in SQLite.
///
/// Note: deleting a person is local only (allowed only when they have no
/// splits), so it is not added to the sync queue.
class SqlitePersonRepository implements PersonRepository {
  /// Creates the repository.
  SqlitePersonRepository(
    this._helper, {
    IdGenerator? ids,
    this._clock = systemClock, // callers pass `clock:`
  }) : _ids = ids ?? IdGenerator();

  final DatabaseHelper _helper;
  final IdGenerator _ids;
  final Clock _clock;

  @override
  Future<List<Person>> getAll() async =>
      PersonDao(await _helper.database).getAll();

  @override
  Future<Person?> getById(int id) async =>
      PersonDao(await _helper.database).getById(id);

  @override
  Future<Person?> findByName(String name) async =>
      PersonDao(await _helper.database).getByName(name);

  @override
  Future<Person> findOrCreate(String name) async =>
      await findByName(name) ?? await add(name: name);

  @override
  Future<Person> add({
    required String name,
    String? phone,
    String? email,
  }) async {
    final Person person = Person(
      uuid: _ids.uuidV4(),
      name: _cleanName(name),
      phone: _blankToNull(phone),
      email: _blankToNull(email)?.toLowerCase(),
    );
    final Database db = await _helper.database;
    return db.transaction((Transaction txn) async {
      final int id = await PersonDao(txn).insert(person);
      await _enqueue(txn, id, SyncOp.insert);
      return person.copyWith(id: id);
    });
  }

  @override
  Future<Person> update(Person person) async {
    final int? id = person.id;
    if (id == null) {
      throw const InvalidDataException('Person has not been saved yet');
    }
    final Person clean = person.copyWith(name: _cleanName(person.name));
    final Database db = await _helper.database;
    return db.transaction((Transaction txn) async {
      if (await PersonDao(txn).update(clean) == 0) {
        throw NotFoundException('Person $id');
      }
      await _enqueue(txn, id, SyncOp.update);
      return clean;
    });
  }

  @override
  Future<void> delete(int id) async {
    final Database db = await _helper.database;
    await db.transaction((Transaction txn) async {
      final Person? person = await PersonDao(txn).getById(id);
      if (person == null) throw NotFoundException('Person $id');
      if (await SplitDao(txn).countForPerson(id) > 0) {
        throw PersonHasSplitsException(person.name);
      }
      // ON DELETE SET NULL turns their paid expenses into "paid by me".
      await PersonDao(txn).delete(id);
    });
  }

  Future<void> _enqueue(DatabaseExecutor txn, int id, SyncOp op) =>
      SyncQueueDao(txn).enqueue(
        SyncOperation(
          entity: SyncEntity.person,
          entityId: id,
          op: op,
          createdAt: _clock(),
        ),
      );

  String _cleanName(String name) {
    final String clean = name.trim();
    if (clean.isEmpty) {
      throw const InvalidDataException('Name cannot be empty');
    }
    return clean;
  }

  String? _blankToNull(String? value) {
    final String? clean = value?.trim();
    return (clean == null || clean.isEmpty) ? null : clean;
  }
}
