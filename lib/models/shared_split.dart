import 'package:meta/meta.dart';

import 'money.dart';

/// My share of an expense **another user** paid and shared with me
/// (one item of `GET /api/splits`).
///
/// Example JSON:
/// ```json
/// {"id": 7, "owner": "aarav", "expense_uuid": "…", "amount_minor": 85000,
///  "currency": "NPR", "description": "lunch and coffee", "category": "Food",
///  "date_time": "2026-11-30T07:15:00Z", "deleted": false,
///  "share_minor": 42500, "settled": false,
///  "modified": "2026-11-30T07:16:02.123Z"}
/// ```
@immutable
class SharedSplit {
  /// Creates a shared split.
  const SharedSplit({
    required this.id,
    required this.owner,
    required this.total,
    required this.share,
    required this.description,
    required this.category,
    required this.dateTime,
    required this.modified,
    this.settled = false,
    this.deleted = false,
  });

  /// Parses one JSON object from the API into a typed Dart object.
  ///
  /// `as int` / `as String` are *casts*: if the server sent something
  /// unexpected, a `TypeError` is thrown here – in one place – instead of
  /// odd behaviour somewhere in the UI later.
  factory SharedSplit.fromJson(Map<String, Object?> json) {
    final String currency =
        json['currency'] as String? ?? Money.defaultCurrency;
    return SharedSplit(
      id: json['id'] as int,
      owner: json['owner'] as String,
      total: Money(json['amount_minor'] as int, currency: currency),
      share: Money(json['share_minor'] as int, currency: currency),
      description: json['description'] as String? ?? '',
      category: json['category'] as String? ?? 'Other',
      dateTime: DateTime.parse(json['date_time'] as String).toLocal(),
      modified: DateTime.parse(json['modified'] as String).toLocal(),
      settled: json['settled'] as bool? ?? false,
      deleted: json['deleted'] as bool? ?? false,
    );
  }

  /// The server's id of the split (used to mark it settled).
  final int id;

  /// Username of the person who paid and shared it.
  final String owner;

  /// The whole expense.
  final Money total;

  /// My part of it – what I owe [owner].
  final Money share;

  /// What it was for.
  final String description;

  /// Category name (matched to a local category by name).
  final String category;

  /// When the money was spent.
  final DateTime dateTime;

  /// When the server last changed the split or its expense.
  final DateTime modified;

  /// True once I paid my share back.
  final bool settled;

  /// True when the owner deleted the expense.
  final bool deleted;

  /// Converts back to JSON (used by tests and for debugging).
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'owner': owner,
    'amount_minor': total.minor,
    'currency': total.currency,
    'share_minor': share.minor,
    'description': description,
    'category': category,
    'date_time': dateTime.toUtc().toIso8601String(),
    'modified': modified.toUtc().toIso8601String(),
    'settled': settled,
    'deleted': deleted,
  };

  @override
  bool operator ==(Object other) =>
      other is SharedSplit &&
      other.id == id &&
      other.share == share &&
      other.settled == settled &&
      other.deleted == deleted;

  @override
  int get hashCode => Object.hash(id, share, settled, deleted);

  @override
  String toString() => 'SharedSplit($id, $owner, $share of $total)';
}
