import 'package:meta/meta.dart';

/// One person's share of one expense (table `expense_split`).
///
/// This is the *junction table* of a many-to-many relationship: one expense
/// can be split between many people, and one person can share many
/// expenses. Its primary key is the pair (expense_id, person_id).
///
/// Example: I paid Rs 850 for lunch with Aarav → one split row
/// (lunch, Aarav, 42500 paisa, settled: false) = "Aarav owes me Rs 425".
@immutable
class ExpenseSplit {
  /// Creates a split.
  const ExpenseSplit({
    required this.expenseId,
    required this.personId,
    required this.shareMinor,
    this.settled = false,
  });

  /// Rebuilds a split from a database row.
  factory ExpenseSplit.fromMap(Map<String, Object?> map) {
    return ExpenseSplit(
      expenseId: map['expense_id'] as int,
      personId: map['person_id'] as int,
      shareMinor: map['share_minor'] as int,
      settled: map['settled'] == 1,
    );
  }

  /// Foreign key to the expense.
  final int expenseId;

  /// Foreign key to the person who owes this share.
  final int personId;

  /// The share in minor units, same currency as the expense.
  final int shareMinor;

  /// True once the person has paid their share back.
  final bool settled;

  /// Converts to a database row.
  Map<String, Object?> toMap() => <String, Object?>{
    'expense_id': expenseId,
    'person_id': personId,
    'share_minor': shareMinor,
    'settled': settled ? 1 : 0,
  };

  /// Converts to API JSON; the server identifies both sides by UUID.
  Map<String, Object?> toJson({
    required String expenseUuid,
    required String personUuid,
  }) => <String, Object?>{
    'expense_uuid': expenseUuid,
    'person_uuid': personUuid,
    'share_minor': shareMinor,
    'settled': settled,
  };

  /// Returns a copy with some fields changed.
  ExpenseSplit copyWith({int? expenseId, int? shareMinor, bool? settled}) {
    return ExpenseSplit(
      expenseId: expenseId ?? this.expenseId,
      personId: personId,
      shareMinor: shareMinor ?? this.shareMinor,
      settled: settled ?? this.settled,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is ExpenseSplit &&
      other.expenseId == expenseId &&
      other.personId == personId &&
      other.shareMinor == shareMinor &&
      other.settled == settled;

  @override
  int get hashCode => Object.hash(expenseId, personId, shareMinor, settled);

  @override
  String toString() =>
      'ExpenseSplit(expense $expenseId, person $personId, $shareMinor)';
}
