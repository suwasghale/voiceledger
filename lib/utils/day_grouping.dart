import 'package:intl/intl.dart';
import 'package:meta/meta.dart';

import '../models/category.dart';
import '../models/expense.dart';
import '../models/money.dart';
import 'date_utils.dart';
import 'money_format.dart';

/// All expenses of one calendar day, for the History list headers.
@immutable
class DayGroup {
  /// Creates a group.
  const DayGroup({required this.day, required this.items, required this.total});

  /// Midnight of the day.
  final DateTime day;

  /// The day's expenses, newest first.
  final List<Expense> items;

  /// Sum of the items in the display currency.
  final Money total;
}

/// Pure helpers for the History screen (easy to unit-test).
abstract final class DayGrouping {
  /// Groups [expenses] (already sorted newest first) by calendar day.
  /// Only amounts in [currency] are added to each day's total.
  static List<DayGroup> group(
    List<Expense> expenses, {
    String currency = Money.defaultCurrency,
  }) {
    final List<DayGroup> groups = <DayGroup>[];
    for (final Expense e in expenses) {
      final DateTime day = CalendarUtils.startOfDay(e.dateTime);
      final Money add = e.amount.currency == currency
          ? e.amount
          : Money.zero(currency: currency);
      if (groups.isNotEmpty && groups.last.day == day) {
        final DayGroup last = groups.removeLast();
        groups.add(
          DayGroup(
            day: day,
            items: <Expense>[...last.items, e],
            total: last.total + add,
          ),
        );
      } else {
        groups.add(DayGroup(day: day, items: <Expense>[e], total: add));
      }
    }
    return groups;
  }

  /// "Today", "Yesterday", "Mon 23 Nov", or "Fri 12 Dec 2025" for another year.
  static String label(DateTime day, DateTime now) {
    final DateTime today = CalendarUtils.startOfDay(now);
    final DateTime d = CalendarUtils.startOfDay(day);
    if (d == today) return 'Today';
    if (d == DateTime(today.year, today.month, today.day - 1)) {
      return 'Yesterday';
    }
    return DateFormat(d.year == today.year ? 'EEE d MMM' : 'EEE d MMM yyyy')
        .format(d);
  }

  /// The text sent by "Share" for one expense, e.g.
  /// "Rs 850 · Lunch and coffee · Food · Mon 30 Nov 2026 (shared from VoiceLedger)".
  static String shareText(Expense e, Category? category) {
    final String what = e.description.trim().isEmpty
        ? (category?.name ?? 'Expense')
        : e.description.trim();
    final String line = <String>[
      MoneyFormat.format(e.amount),
      what[0].toUpperCase() + what.substring(1),
      ?category?.name,
      DateFormat('EEE d MMM yyyy').format(e.dateTime),
    ].join(' · ');
    return '$line (shared from VoiceLedger)';
  }
}
