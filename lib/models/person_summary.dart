import 'package:meta/meta.dart';

import 'expense.dart';
import 'expense_split.dart';
import 'money.dart';
import 'person.dart';

/// One shared expense as seen from one person's page.
typedef SharedItem = ({Expense expense, ExpenseSplit split});

/// A person plus everything we share with them (for the People screen).
@immutable
class PersonSummary {
  /// Creates a summary.
  const PersonSummary({
    required this.person,
    required this.balance,
    required this.items,
  });

  /// The person.
  final Person person;

  /// Net balance: positive = they owe me, negative = I owe them.
  final Money balance;

  /// Shared expenses, newest first (settled ones included).
  final List<SharedItem> items;

  /// Items not yet paid back.
  List<SharedItem> get openItems =>
      items.where((SharedItem i) => !i.split.settled).toList();

  /// True when nobody owes anybody.
  bool get isSettled => balance.isZero;

  /// "Aarav owes you Rs 425" / "You owe Sita Rs 300" / "All settled".
  String describe(String Function(Money) format) {
    if (balance.isZero) return 'All settled';
    return balance.isNegative
        ? 'You owe ${person.name} ${format(-balance)}'
        : '${person.name} owes you ${format(balance)}';
  }
}
