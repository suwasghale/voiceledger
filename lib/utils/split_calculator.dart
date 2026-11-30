import '../models/expense.dart';
import '../models/expense_split.dart';
import '../models/money.dart';

/// Pure functions for bill splitting.
///
/// **How split rows are stored** (one rule, two directions):
/// a row in `expense_split` is always a debt *between me and that person*.
/// * Expense paid by **me** → row (Aarav, 425) means *Aarav owes me 425*.
/// * Expense paid by **Sita** → row (Sita, 300) means *I owe Sita 300*
///   (my share). Debts between two other people are not my business and
///   are not stored.
abstract final class SplitCalculator {
  /// Shares for an equal split, ready for `ExpenseDraft.shares`.
  ///
  /// * [personIds] – the other people in the split (ids).
  /// * [paidByPersonId] – who paid; null = me.
  ///
  /// Everyone, including me and the payer, pays an equal part. Leftover
  /// paisa go to *me* (first in the list), so other people's shares are
  /// never rounded up against them.
  ///
  /// Examples for Rs 1000:
  /// * I paid, split with A and B → `{A: 333.33, B: 333.33}` (I pay 333.34)
  /// * Sita paid, nobody else     → `{Sita: 500}` = I owe Sita 500
  static Map<int, int> equalShares({
    required Money amount,
    required List<int> personIds,
    int? paidByPersonId,
  }) {
    // Everyone involved apart from me, without duplicates.
    // `?paidByPersonId` is a *null-aware element*: it is added to the set
    // only when it is not null.
    final List<int> others = <int>{...personIds, ?paidByPersonId}.toList();
    if (others.isEmpty) return const <int, int>{};

    // allocate() puts the extra paisa first – and I am first.
    final List<Money> parts = amount.allocate(others.length + 1);
    final Money myShare = parts.first;

    if (paidByPersonId == null) {
      // I paid: each other person owes me their part.
      return <int, int>{
        for (int i = 0; i < others.length; i++) others[i]: parts[i + 1].minor,
      };
    }
    // Someone else paid: I owe the payer my part.
    return <int, int>{paidByPersonId: myShare.minor};
  }

  /// Net balance with each person: **positive = they owe me**,
  /// negative = I owe them. Settled shares and deleted expenses are ignored.
  ///
  /// Each entry is a Dart *record* `(expense: …, splits: …)`, a light way
  /// to pass two values together without writing a class.
  static Map<int, Money> balances(
    Iterable<({Expense expense, List<ExpenseSplit> splits})> entries, {
    String currency = Money.defaultCurrency,
  }) {
    final Map<int, Money> result = <int, Money>{};
    for (final (:Expense expense, :List<ExpenseSplit> splits) in entries) {
      if (expense.deleted) continue;
      for (final ExpenseSplit split in splits) {
        if (split.settled) continue;
        final int sign;
        if (expense.paidByMe) {
          sign = 1; // they owe me
        } else if (expense.paidByPersonId == split.personId) {
          sign = -1; // I owe the payer
        } else {
          continue; // between two other people
        }
        result[split.personId] =
            (result[split.personId] ?? Money.zero(currency: currency)) +
            Money(sign * split.shareMinor, currency: currency);
      }
    }
    // Drop people who are exactly even.
    result.removeWhere((int _, Money m) => m.isZero);
    return result;
  }
}
