import '../data/app_repositories.dart';
import '../data/repositories/sync_repository.dart';
import '../models/category.dart';
import '../models/expense.dart';
import '../models/expense_split.dart';
import '../models/person.dart';
import '../models/shared_split.dart';
import '../models/sync_operation.dart';
import 'api_client.dart';

/// What one sync did (shown on the Sync screen).
typedef SyncReport = ({
  int sent,
  int failed,
  int received,
  int shared,
  DateTime? serverTime,
});

/// Offline-first sync between the phone's SQLite database and the API.
///
/// 1. **Push**: send the `sync_queue` oldest-first. Each change is sent as
///    the record's *current* state, so sending twice is harmless (the
///    server matches on `client_uuid`). Sent rows leave the queue.
/// 2. **Pull**: download contacts, my expenses and splits shared with me
///    that changed since the last sync, and merge them (*last write wins*
///    on `updated_at`).
///
/// If the network fails, the queue simply stays for next time: nothing is
/// lost and the app keeps working offline.
class SyncService {
  /// Creates the service.
  SyncService({required this.api, required this.repositories});

  /// The logged-in API client.
  final ApiClient api;

  /// Local data.
  final AppRepositories repositories;

  SyncRepository get _sync => repositories.sync;

  /// Runs push then pull. [since] = last sync time (null = everything).
  ///
  /// Throws [NetworkException] / [UnauthorizedException] /
  /// [ServerException] when the whole sync must stop; a single change the
  /// server refuses ([ValidationException]) is only counted as failed.
  Future<SyncReport> run({DateTime? since}) async {
    final ({int sent, int failed}) pushed = await push();
    final ({int received, int shared, DateTime? serverTime}) pulled =
        await pull(since: since);
    return (
      sent: pushed.sent,
      failed: pushed.failed,
      received: pulled.received,
      shared: pulled.shared,
      serverTime: pulled.serverTime,
    );
  }

  // ---------------------------------------------------------------- push ---

  /// Sends every waiting local change.
  Future<({int sent, int failed})> push() async {
    int sent = 0, failed = 0;
    // A record changed 5 times offline is sent once (its latest state).
    final Set<String> done = <String>{};
    for (final SyncOperation op in await _sync.pending()) {
      final String key = '${op.entity.name}:${op.entityId}';
      if (!done.contains(key)) {
        try {
          switch (op.entity) {
            case SyncEntity.person:
              await _pushPerson(op.entityId);
            case SyncEntity.expense:
              await _pushExpense(op.entityId);
          }
          done.add(key);
          sent++;
        } on ValidationException catch (e) {
          // This change is wrong for the server; keep it, go on.
          await _sync.markFailed(op.id!, e.message);
          failed++;
          continue;
        } on ApiException catch (e) {
          // Offline / logged out / server down: stop, try again later.
          await _sync.markFailed(op.id!, e.message);
          rethrow;
        }
      }
      await _sync.markSent(op.id!);
    }
    return (sent: sent, failed: failed);
  }

  Future<Person?> _pushPerson(int id) async {
    final Person? person = await repositories.people.getById(id);
    if (person == null) return null; // deleted on this phone meanwhile
    final Map<String, Object?> json = await api.pushPerson(person.toJson());
    final int remoteId = json['id']! as int;
    await _sync.setRemoteId(SyncEntity.person, id, remoteId);
    return person.copyWith(remoteId: remoteId);
  }

  Future<void> _pushExpense(int id) async {
    final Expense? expense = await repositories.expenses.getById(id);
    if (expense == null) return;
    final List<ExpenseSplit> splits = await repositories.expenses.splitsFor(id);

    if (expense.isShared) {
      // Someone else's expense: the only thing I can change is whether I
      // paid my share back (PATCH /api/splits/{id}).
      final int? splitId = expense.remoteId;
      if (splitId != null && splits.isNotEmpty) {
        await api.setSplitSettled(splitId, settled: splits.first.settled);
      }
      return;
    }

    final Category? category = await repositories.categories.getById(
      expense.categoryId,
    );
    final List<Map<String, Object?>> shares = <Map<String, Object?>>[];
    // The server stores who owes *me*, so only expenses I paid have splits.
    if (expense.paidByMe) {
      for (final ExpenseSplit split in splits) {
        Person? person = await repositories.people.getById(split.personId);
        if (person == null) continue;
        // Make sure the contact exists on the server before using it.
        if (person.remoteId == null) person = await _pushPerson(person.id!);
        shares.add(
          split.toJson(expenseUuid: expense.uuid, personUuid: person!.uuid)
            ..remove('expense_uuid'),
        );
      }
    }
    final Map<String, Object?> json = await api.pushExpense(<String, Object?>{
      ...expense.toJson(categoryName: category?.name ?? 'Other'),
      'splits': shares,
    });
    await _sync.setRemoteId(SyncEntity.expense, id, json['id']! as int);
  }

  // ---------------------------------------------------------------- pull ---

  /// Downloads and merges everything changed on the server since [since].
  Future<({int received, int shared, DateTime? serverTime})> pull({
    DateTime? since,
  }) async {
    int received = 0;

    // Contacts first: expenses refer to them by UUID.
    final Fetched<Map<String, Object?>> people = await api.fetchPeople(
      since: since,
    );
    for (final Map<String, Object?> json in people.items) {
      if (await _sync.mergePerson(Person.fromJson(json)) !=
          MergeResult.unchanged) {
        received++;
      }
    }

    final Fetched<Map<String, Object?>> expenses = await api.fetchExpenses(
      since: since,
    );
    for (final Map<String, Object?> json in expenses.items) {
      final Expense expense = Expense.fromJson(
        json,
        categoryId: await _categoryId(json['category'] as String?),
      );
      final List<RemoteShare> shares = <RemoteShare>[
        for (final Object? s in json['splits'] as List<Object?>? ?? <Object?>[])
          if (s case {
            'person_uuid': final String personUuid,
            'share_minor': final int shareMinor,
            'settled': final bool settled,
          })
            (personUuid: personUuid, shareMinor: shareMinor, settled: settled),
      ];
      final MergeResult result = await _sync.mergeExpense(expense, shares);
      if (result == MergeResult.inserted || result == MergeResult.updated) {
        received++;
      }
    }

    int shared = 0;
    final Fetched<SharedSplit> splits = await api.fetchSharedSplits(
      since: since,
    );
    for (final SharedSplit split in splits.items) {
      final MergeResult result = await _sync.mergeShared(
        split,
        categoryId: await _categoryId(split.category),
      );
      if (result == MergeResult.inserted || result == MergeResult.updated) {
        shared++;
      }
    }

    return (received: received, shared: shared, serverTime: people.serverTime);
  }

  /// Local id of the category called [name] ("Other" if unknown).
  Future<int> _categoryId(String? name) async {
    final Category? match =
        await repositories.categories.getByName(name ?? '') ??
        await repositories.categories.getByName('Other');
    if (match != null) return match.id!;
    return (await repositories.categories.getAll()).first.id!;
  }
}
