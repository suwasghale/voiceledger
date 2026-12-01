/// Date helpers shared by the database, the calculators and the UI.
library;

/// Converts dates to and from the text stored in SQLite.
///
/// SQLite has no date type, so dates are stored as ISO-8601 text in UTC,
/// e.g. `2026-11-30T08:30:00.000Z`. Because every value has *exactly* the
/// same format and length, comparing the strings (`<`, `BETWEEN`,
/// `ORDER BY`) gives the same result as comparing the dates, so SQL can
/// filter by date range.
abstract final class DbDate {
  /// Formats [date] for the database (UTC, millisecond precision).
  ///
  /// Microseconds are dropped on purpose: Dart would otherwise print six
  /// decimals for some dates and three for others, and strings of different
  /// lengths do not sort like dates.
  static String format(DateTime date) {
    final DateTime utc = date.toUtc();
    return DateTime.fromMillisecondsSinceEpoch(
      utc.millisecondsSinceEpoch,
      isUtc: true,
    ).toIso8601String();
  }

  /// Parses a value written by [format] back into a local [DateTime].
  static DateTime parse(String value) => DateTime.parse(value).toLocal();
}

/// Calendar helpers (month keys, day boundaries, days in a month).
abstract final class CalendarUtils {
  /// Month key used by the `budget` table, e.g. `2026-11`.
  static String monthKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-'
      '${date.month.toString().padLeft(2, '0')}';

  /// Day key, e.g. `2026-12-01` (same format as Kotlin's `LocalDate`).
  static String dayKey(DateTime date) =>
      '${monthKey(date)}-${date.day.toString().padLeft(2, '0')}';

  /// Midnight at the start of [date]'s day (local time).
  static DateTime startOfDay(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  /// Midnight at the start of the *next* day (end of [date]'s day, exclusive).
  static DateTime endOfDay(DateTime date) =>
      DateTime(date.year, date.month, date.day + 1);

  /// First moment of [date]'s month.
  static DateTime startOfMonth(DateTime date) =>
      DateTime(date.year, date.month);

  /// First moment of the *next* month (end of [date]'s month, exclusive).
  static DateTime endOfMonth(DateTime date) =>
      DateTime(date.year, date.month + 1);

  /// Number of days in [date]'s month (28–31, leap years included).
  ///
  /// Trick: day 0 of the next month is the last day of this month.
  static int daysInMonth(DateTime date) =>
      DateTime(date.year, date.month + 1, 0).day;
}
