import 'package:meta/meta.dart';

import 'category.dart';
import 'money.dart';

/// One expense understood from a spoken sentence, *before* it is saved.
///
/// "Paid 850 for lunch and coffee, split with Aarav" becomes
/// `ParsedExpense(amount: Rs 850, description: 'lunch and coffee',
/// category: Food, splitWith: ['Aarav'])`.
///
/// The confirmation sheet shows these so the user can fix mistakes
/// before anything is written to the database.
@immutable
class ParsedExpense {
  /// Creates a parsed expense.
  const ParsedExpense({
    required this.amount,
    required this.description,
    required this.category,
    required this.date,
    this.splitWith = const <String>[],
    this.paidBy,
    this.isRecurring = false,
  });

  /// The amount heard.
  final Money amount;

  /// What it was for, e.g. "lunch and coffee" (may be empty).
  final String description;

  /// Category chosen from the keywords ("Other" when nothing matched).
  final Category category;

  /// When it happened ("yesterday" moves it one day back).
  final DateTime date;

  /// Names of the other people sharing the cost (title case).
  final List<String> splitWith;

  /// Who paid, when it was not me ("paid by Sita"); null = me.
  final String? paidBy;

  /// True for "every month" / "monthly".
  final bool isRecurring;

  /// True when someone else is involved (a split or another payer).
  bool get isShared => splitWith.isNotEmpty || paidBy != null;

  /// Returns a copy with some fields changed (used by the edit sheet).
  ParsedExpense copyWith({
    Money? amount,
    String? description,
    Category? category,
    DateTime? date,
    List<String>? splitWith,
    String? paidBy,
    bool clearPaidBy = false,
    bool? isRecurring,
  }) {
    return ParsedExpense(
      amount: amount ?? this.amount,
      description: description ?? this.description,
      category: category ?? this.category,
      date: date ?? this.date,
      splitWith: splitWith ?? this.splitWith,
      paidBy: clearPaidBy ? null : (paidBy ?? this.paidBy),
      isRecurring: isRecurring ?? this.isRecurring,
    );
  }

  @override
  String toString() =>
      'ParsedExpense($amount, "$description", ${category.name}'
      '${splitWith.isEmpty ? '' : ', split with ${splitWith.join(' & ')}'}'
      '${paidBy == null ? '' : ', paid by $paidBy'}'
      '${isRecurring ? ', monthly' : ''})';
}
