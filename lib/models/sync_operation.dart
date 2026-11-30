import 'package:meta/meta.dart';

import '../utils/date_utils.dart';

/// Which kind of record a queued change is about.
enum SyncEntity {
  /// A row of `expense` (its splits travel with it).
  expense,

  /// A row of `person`.
  person,
}

/// What happened to the record.
enum SyncOp {
  /// Created on this phone.
  insert,

  /// Changed on this phone.
  update,

  /// (Soft-)deleted on this phone.
  delete,
}

/// One change waiting to be sent to the server (table `sync_queue`).
///
/// *Offline-first*: every change is saved locally first, and a row is added
/// here **in the same transaction**. When the phone is online, the sync
/// service sends the queue oldest-first and removes rows that succeeded.
@immutable
class SyncOperation {
  /// Creates a queue entry. [id] is null until saved.
  const SyncOperation({
    required this.entity,
    required this.entityId,
    required this.op,
    required this.createdAt,
    this.attempts = 0,
    this.lastError,
    this.id,
  });

  /// Rebuilds an entry from a database row.
  factory SyncOperation.fromMap(Map<String, Object?> map) {
    return SyncOperation(
      id: map['id'] as int?,
      entity: SyncEntity.values.byName(map['entity'] as String),
      entityId: map['entity_id'] as int,
      op: SyncOp.values.byName(map['op'] as String),
      createdAt: DbDate.parse(map['created_at'] as String),
      attempts: map['attempts'] as int? ?? 0,
      lastError: map['last_error'] as String?,
    );
  }

  /// Primary key (also gives the order of changes).
  final int? id;

  /// Expense or person.
  final SyncEntity entity;

  /// Local id of the changed row.
  final int entityId;

  /// Insert, update or delete.
  final SyncOp op;

  /// When the change was made.
  final DateTime createdAt;

  /// How many times sending has failed so far.
  final int attempts;

  /// The last error message, shown on the Sync screen.
  final String? lastError;

  /// Converts to a database row.
  Map<String, Object?> toMap() => <String, Object?>{
    if (id != null) 'id': id,
    'entity': entity.name,
    'entity_id': entityId,
    'op': op.name,
    'created_at': DbDate.format(createdAt),
    'attempts': attempts,
    'last_error': lastError,
  };

  @override
  bool operator ==(Object other) =>
      other is SyncOperation &&
      other.id == id &&
      other.entity == entity &&
      other.entityId == entityId &&
      other.op == op;

  @override
  int get hashCode => Object.hash(id, entity, entityId, op);

  @override
  String toString() => 'SyncOperation($id, ${op.name} ${entity.name} $entityId)';
}
