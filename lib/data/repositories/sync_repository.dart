import '../../models/expense.dart';
import '../../models/person.dart';
import '../../models/shared_split.dart';
import '../../models/sync_operation.dart';

/// One share of an expense as the server describes it: the person is
/// identified by UUID because local ids differ on every phone.
typedef RemoteShare = ({String personUuid, int shareMinor, bool settled});

/// What happened when one row from the server was merged.
enum MergeResult {
  /// New row saved on this phone.
  inserted,

  /// Existing row changed.
  updated,

  /// The phone already had this (or a newer) version.
  unchanged,

  /// Ignored (e.g. deleted on the server and never seen here).
  skipped,
}

/// Local-database side of syncing. Used only by `SyncService`.
///
/// Unlike the normal repositories, these writes do **not** add rows to
/// `sync_queue`: data that came *from* the server must not be sent back.
abstract interface class SyncRepository {
  /// Waiting local changes, oldest first.
  Future<List<SyncOperation>> pending();

  /// Number of waiting changes.
  Future<int> pendingCount();

  /// Removes a change the server accepted.
  Future<void> markSent(int operationId);

  /// Keeps a change for later and remembers why it failed.
  Future<void> markFailed(int operationId, String error);

  /// Stores the server's id for a local expense or person.
  Future<void> setRemoteId(SyncEntity entity, int localId, int remoteId);

  /// Saves a contact from the server (matched by UUID).
  Future<MergeResult> mergePerson(Person incoming);

  /// Saves one of *my* expenses changed on another phone (matched by UUID,
  /// *last write wins* on `updatedAt`). Payer and photo stay as they are.
  Future<MergeResult> mergeExpense(Expense incoming, List<RemoteShare> shares);

  /// Saves an expense another user shared with me as a read-only local
  /// expense: amount = my share, paid by them, `sharedFrom` = their name.
  Future<MergeResult> mergeShared(SharedSplit split, {required int categoryId});
}
