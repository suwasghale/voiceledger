import 'package:sqflite/sqflite.dart';

import '../../models/expense.dart';
import '../../models/expense_split.dart';
import '../../models/money.dart';
import '../../models/person.dart';
import '../../models/shared_split.dart';
import '../../models/sync_operation.dart';
import '../../utils/clock.dart';
import '../../utils/id_generator.dart';
import '../daos/expense_dao.dart';
import '../daos/person_dao.dart';
import '../daos/split_dao.dart';
import '../daos/sync_queue_dao.dart';
import '../database_helper.dart';
import 'sync_repository.dart';

/// [SyncRepository] stored in SQLite. Each merge is one transaction.
class SqliteSyncRepository implements SyncRepository {
  /// Creates the repository.
  SqliteSyncRepository(
    this._helper, {
    IdGenerator? ids,
    this._clock = systemClock,
  }) : _ids = ids ?? IdGenerator();

  final DatabaseHelper _helper;
  final IdGenerator _ids;
  final Clock _clock;

  @override
  Future<List<SyncOperation>> pending() async =>
      SyncQueueDao(await _helper.database).pending();

  @override
  Future<int> pendingCount() async =>
      SyncQueueDao(await _helper.database).count();

  @override
  Future<void> markSent(int operationId) async =>
      SyncQueueDao(await _helper.database).remove(operationId);

  @override
  Future<void> markFailed(int operationId, String error) async =>
      SyncQueueDao(await _helper.database).markFailed(operationId, error);

  @override
  Future<void> setRemoteId(SyncEntity entity, int localId, int remoteId) async {
    final Database db = await _helper.database;
    // Only remote_id changes: updated_at stays, so this is not a "change".
    await db.update(
      entity == SyncEntity.expense ? 'expense' : 'person',
      <String, Object?>{'remote_id': remoteId},
      where: 'id = ?',
      whereArgs: <Object?>[localId],
    );
  }

  @override
  Future<MergeResult> mergePerson(Person incoming) async {
    final Database db = await _helper.database;
    return db.transaction((Transaction txn) async {
      final PersonDao people = PersonDao(txn);
      final Person? local = await people.getByUuid(incoming.uuid);
      if (local == null) {
        await people.insert(incoming);
        return MergeResult.inserted;
      }
      final Person merged = Person(
        id: local.id,
        uuid: local.uuid,
        name: incoming.name,
        phone: incoming.phone,
        email: incoming.email,
        remoteId: incoming.remoteId ?? local.remoteId,
      );
      if (merged == local) return MergeResult.unchanged;
      await people.update(merged);
      return MergeResult.updated;
    });
  }

  @override
  Future<MergeResult> mergeExpense(
    Expense incoming,
    List<RemoteShare> shares,
  ) async {
    final Database db = await _helper.database;
    return db.transaction((Transaction txn) async {
      final ExpenseDao expenses = ExpenseDao(txn);
      final Expense? local = await expenses.getByUuid(incoming.uuid);
      final int id;
      final bool replaceSplits;
      final MergeResult result;
      if (local == null) {
        if (incoming.deleted) return MergeResult.skipped;
        id = await expenses.insert(incoming);
        replaceSplits = true;
        result = MergeResult.inserted;
      } else {
        if (local.isShared) return MergeResult.skipped;
        // Last write wins: only a *newer* server version replaces ours.
        if (!incoming.updatedAt.isAfter(local.updatedAt)) {
          return MergeResult.unchanged;
        }
        id = local.id!;
        await expenses.update(
          Expense(
            id: id,
            uuid: local.uuid,
            amount: incoming.amount,
            description: incoming.description,
            categoryId: incoming.categoryId,
            // The server does not know the payer or the photo: keep ours.
            paidByPersonId: local.paidByPersonId,
            photoPath: local.photoPath,
            paymentMethod: incoming.paymentMethod,
            dateTime: incoming.dateTime,
            lat: incoming.lat,
            lng: incoming.lng,
            isRecurring: incoming.isRecurring,
            createdAt: local.createdAt,
            updatedAt: incoming.updatedAt,
            remoteId: incoming.remoteId ?? local.remoteId,
            deleted: incoming.deleted,
          ),
        );
        // Splits on the server only exist for expenses I paid.
        replaceSplits = local.paidByMe;
        result = MergeResult.updated;
      }
      if (replaceSplits) {
        final PersonDao people = PersonDao(txn);
        final List<ExpenseSplit> splits = <ExpenseSplit>[];
        for (final RemoteShare share in shares) {
          final Person? person = await people.getByUuid(share.personUuid);
          if (person == null) continue; // contact not on this phone (yet)
          splits.add(
            ExpenseSplit(
              expenseId: id,
              personId: person.id!,
              shareMinor: share.shareMinor,
              settled: share.settled,
            ),
          );
        }
        await SplitDao(txn).replaceForExpense(id, splits);
      }
      return result;
    });
  }

  @override
  Future<MergeResult> mergeShared(
    SharedSplit split, {
    required int categoryId,
  }) async {
    final Database db = await _helper.database;
    return db.transaction((Transaction txn) async {
      final ExpenseDao expenses = ExpenseDao(txn);
      // A fixed UUID per server split, so the next sync finds it again.
      final String uuid = 'shared-${split.id}';
      final Expense? local = await expenses.getByUuid(uuid);
      if (local == null && (split.deleted || split.share.isZero)) {
        return MergeResult.skipped;
      }

      // The person who paid: an existing contact with that name, or a new
      // local-only contact (not queued: it came from the server).
      final PersonDao people = PersonDao(txn);
      Person? owner = await people.getByName(split.owner);
      if (owner == null) {
        final Person created = Person(uuid: _ids.uuidV4(), name: split.owner);
        owner = created.copyWith(id: await people.insert(created));
      }

      final Expense expense = Expense(
        id: local?.id,
        uuid: uuid,
        amount: split.share.isZero
            ? (local?.amount ?? split.share)
            : Money(split.share.minor, currency: split.share.currency),
        description: split.description,
        categoryId: categoryId,
        paidByPersonId: owner.id,
        dateTime: split.dateTime,
        createdAt: local?.createdAt ?? _clock(),
        updatedAt: split.modified,
        remoteId: split.id,
        deleted: split.deleted,
        sharedFrom: split.owner,
      );
      final int id;
      if (local == null) {
        id = await expenses.insert(expense);
      } else {
        id = local.id!;
        await expenses.update(expense);
      }
      // One split row: "I owe <owner> my share" (see SplitCalculator).
      await SplitDao(txn).replaceForExpense(id, <ExpenseSplit>[
        ExpenseSplit(
          expenseId: id,
          personId: owner.id!,
          shareMinor: split.share.minor,
          settled: split.settled,
        ),
      ]);
      return local == null ? MergeResult.inserted : MergeResult.updated;
    });
  }
}
