import 'package:intl/intl.dart';

import '../models/money.dart';
import '../models/person_summary.dart';
import 'money_format.dart';

/// Builds the friendly "settle up" message sent through the share sheet.
abstract final class SettleUp {
  /// The message for [summary], listing every open shared expense, e.g.
  ///
  /// ```text
  /// Hi Aarav! Quick reminder from VoiceLedger: you owe me Rs 425.
  /// • Lunch and coffee – Rs 425 (30 Nov)
  /// Thanks!
  /// ```
  ///
  /// Returns null when everything is settled (nothing to send).
  static String? message(PersonSummary summary) {
    if (summary.balance.isZero) return null;
    final bool theyOweMe = !summary.balance.isNegative;
    final String name = summary.person.name;
    final String total = MoneyFormat.format(
      theyOweMe ? summary.balance : -summary.balance,
    );

    final List<String> lines = <String>[
      theyOweMe
          ? 'Hi $name! Quick reminder from VoiceLedger: you owe me $total.'
          : 'Hi $name! I owe you $total – here is what for:',
    ];
    for (final SharedItem item in summary.openItems) {
      // Only items that point the same way as the balance's main direction
      // are listed: what *they* owe me, or what *I* owe them.
      final bool owedToMe = item.expense.paidByMe;
      if (owedToMe != theyOweMe) continue;
      final String what = item.expense.description.trim().isEmpty
          ? 'Expense'
          : item.expense.description.trim();
      final Money share = Money(
        item.split.shareMinor,
        currency: item.expense.amount.currency,
      );
      lines.add(
        '• ${what[0].toUpperCase()}${what.substring(1)} – '
        '${MoneyFormat.format(share)} '
        '(${DateFormat('d MMM').format(item.expense.dateTime)})',
      );
    }
    lines.add(theyOweMe ? 'Thanks!' : 'I will pay you back soon.');
    return lines.join('\n');
  }
}
