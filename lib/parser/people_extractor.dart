import 'package:meta/meta.dart';

/// What [PeopleExtractor] found, plus the sentence with those parts removed.
@immutable
class PeopleResult {
  /// Creates a result.
  const PeopleResult({
    required this.remaining,
    this.splitWith = const <String>[],
    this.paidBy,
  });

  /// The sentence without the "split with …" / "paid by …" parts.
  final String remaining;

  /// Names after "split with" (title case, "me" removed).
  final List<String> splitWith;

  /// Name after "paid by", or before "paid" ("Aarav paid …").
  final String? paidBy;
}

/// Step 3 of parsing: find who shares the cost and who paid.
///
/// These phrases apply to the *whole* sentence ("1200 on groceries and
/// 300 on taxi, split with Sita" → both items are shared with Sita), so
/// they are taken out *before* the sentence is cut into items.
abstract final class PeopleExtractor {
  /// What ends a list of names. A comma does *not* end it, because
  /// "split between Aarav, Sita and Ram" is one list; a number, a
  /// semicolon or words like "paid", "for", "every" do.
  static const String _stop =
      r'(?=\s*(?:;|\bpaid\b|\bevery\b|\bmonthly\b|\bfor\b|\bon\b|'
      r'\byesterday\b|\btoday\b|\d|$))';

  /// "split with A and B", "shared between A, B & C", "split it with A".
  static final RegExp _split = RegExp(
    r'\b(?:split|splitting|shared?|divided?)\s+(?:it\s+|this\s+|equally\s+)?'
    r'(?:with|between|among|amongst)\s+(.+?)' '$_stop',
  );

  /// "paid by Sita".
  static final RegExp _paidBy = RegExp(r'\bpaid\s+by\s+([a-z]+)\b');

  /// "Aarav paid 600 …" at the start of the sentence.
  static final RegExp _namePaid = RegExp(r'^([a-z]+)\s+paid\b');

  /// Words that look like a name before "paid" but are not.
  static const Set<String> _notNames = <String>{
    'i', 'we', 'me', 'you', 'have', 'had', 'just', 'already', 'also',
    'and', 'then', 'today', 'yesterday', 'rs',
  };

  /// Words that are never part of a person's name.
  static const Set<String> _notNameWords = <String>{
    'me', 'myself', 'i', 'us', 'you', 'everyone', 'the', 'my', 'friend',
    'friends',
  };

  /// Extracts split names and the payer from a *normalised* sentence.
  static PeopleResult extract(String text) {
    String remaining = text;
    final List<String> splitWith = <String>[];
    String? paidBy;

    final RegExpMatch? split = _split.firstMatch(remaining);
    if (split != null) {
      splitWith.addAll(_names(split[1]!));
      remaining = remaining.replaceRange(split.start, split.end, ' ');
    }

    final RegExpMatch? by = _paidBy.firstMatch(remaining);
    if (by != null && !_notNames.contains(by[1])) {
      paidBy = _titleCase(by[1]!);
      remaining = remaining.replaceRange(by.start, by.end, ' ');
    } else {
      final RegExpMatch? first = _namePaid.firstMatch(remaining.trim());
      if (first != null && !_notNames.contains(first[1])) {
        paidBy = _titleCase(first[1]!);
        // Keep the word "paid", drop the name: "aarav paid 600" → "paid 600".
        remaining = remaining.trim().replaceFirst(first[1]!, '');
      }
    }

    // A payer is not also someone who owes the payer.
    splitWith.removeWhere((String n) => n == paidBy);

    return PeopleResult(
      remaining: remaining.replaceAll(RegExp(r'\s+'), ' ').trim(),
      splitWith: splitWith,
      paidBy: paidBy,
    );
  }

  /// "aarav , sita and ram" → [Aarav, Sita, Ram] (no "me", no duplicates).
  static List<String> _names(String list) {
    final List<String> names = <String>[];
    for (final String part in list.split(RegExp(r'\s*(?:,|&|\band\b)\s*'))) {
      final String name = part
          .split(' ')
          .where((String w) => w.isNotEmpty && !_notNameWords.contains(w))
          .join(' ');
      if (name.isEmpty) continue;
      final String title = _titleCase(name);
      if (!names.contains(title)) names.add(title);
    }
    return names;
  }

  /// "aarav kc" → "Aarav Kc".
  static String _titleCase(String s) => s
      .split(' ')
      .where((String w) => w.isNotEmpty)
      .map((String w) => w[0].toUpperCase() + w.substring(1))
      .join(' ');
}
