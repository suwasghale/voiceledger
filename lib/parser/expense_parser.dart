import '../models/category.dart';
import '../models/money.dart';
import '../models/parsed_expense.dart';
import '../utils/clock.dart';
import 'amount_extractor.dart';
import 'category_matcher.dart';
import 'people_extractor.dart';
import 'text_normalizer.dart';

/// Turns a spoken sentence into one or more [ParsedExpense]s.
///
/// It is **rule-based** (regular expressions and word lists), runs fully
/// offline, and is pure Dart, so it is fast and easy to unit-test.
///
/// Pipeline for "Spent 1,200 on groceries and 300 on taxi, split with Sita":
/// 1. normalise → `spent 1200 on groceries and 300 on taxi , split with sita`
/// 2. sentence-wide parts → split with [Sita]; recurring / yesterday flags
/// 3. cut into items at "and" / "," / ";" → `spent 1200 on groceries`,
///    `300 on taxi` (pieces without a number are glued to a neighbour,
///    so "lunch and coffee" stays one item)
/// 4. per item: amount, description, category
class ExpenseParser {
  /// Creates a parser that knows [categories] (with their keywords).
  ExpenseParser({
    required List<Category> categories,
    this.currency = Money.defaultCurrency,
    this._clock = systemClock, // callers pass `clock:`
    String fallbackCategoryName = 'Other',
  }) : _matcher = CategoryMatcher(
         categories,
         fallbackName: fallbackCategoryName,
       );

  /// Currency given to every parsed amount.
  final String currency;
  final CategoryMatcher _matcher;
  final Clock _clock;

  /// Words removed from the start or end of a description because they
  /// describe the action, not the thing ("paid 850 for lunch" → "lunch").
  static const Set<String> _edgeFillers = <String>{
    'i', 'we', 'paid', 'pay', 'spent', 'spend', 'bought', 'buy', 'gave',
    'cost', 'costs', 'was', 'were', 'for', 'on', 'at', 'of', 'to', 'the',
    'a', 'an', 'it', 'about', 'around', 'just', 'and', 'rs', 'rupees',
    'rupee', 'worth', 'add', 'log', 'record', 'expense', 'some', 'also',
    'today', 'then', ',', ';', '&',
  };

  static final RegExp _recurring = RegExp(
    r'\b(?:every\s+month|each\s+month|per\s+month|monthly|a\s+month)\b',
  );
  static final RegExp _dayBeforeYesterday = RegExp(
    r'\bday\s+before\s+yesterday\b',
  );
  static final RegExp _yesterday = RegExp(r'\byesterday\b');
  static final RegExp _today = RegExp(r'\btoday\b');

  /// Item separators: comma, semicolon, "&", and the words and/plus/also.
  static final RegExp _separator = RegExp(r'\s(?:,|;|&|and|plus|also)\s');

  /// Parses [sentence]. Returns an empty list when no amount was heard.
  List<ParsedExpense> parse(String sentence) {
    String text = TextNormalizer.normalize(sentence);
    if (text.isEmpty) return const <ParsedExpense>[];

    // --- sentence-wide information -------------------------------------
    final bool recurring = _recurring.hasMatch(text);
    text = text.replaceAll(_recurring, ' ');

    int dayOffset = 0;
    if (_dayBeforeYesterday.hasMatch(text)) {
      dayOffset = -2;
      text = text.replaceAll(_dayBeforeYesterday, ' ');
    } else if (_yesterday.hasMatch(text)) {
      dayOffset = -1;
    }
    text = text.replaceAll(_yesterday, ' ').replaceAll(_today, ' ');

    final PeopleResult people = PeopleExtractor.extract(text);
    text = people.remaining;

    final DateTime now = _clock();
    final DateTime date = DateTime(
      now.year,
      now.month,
      now.day + dayOffset,
      now.hour,
      now.minute,
    );

    // --- items -----------------------------------------------------------
    return <ParsedExpense>[
      for (final _Item item in _splitIntoItems(text))
        ParsedExpense(
          amount: Money(item.amount.minor, currency: currency),
          description: item.description,
          category: _matcher.match(item.description.isEmpty
              ? item.text
              : item.description),
          date: date,
          splitWith: people.splitWith,
          paidBy: people.paidBy,
          isRecurring: recurring,
        ),
    ];
  }

  /// Cuts the text at separators and pairs each piece with its amount.
  List<_Item> _splitIntoItems(String text) {
    // Pad with spaces so separators at the very start/end also match.
    final List<String> pieces = ' $text '
        .split(_separator)
        .map((String p) => p.trim())
        .where((String p) => p.isNotEmpty)
        .toList();

    final List<_Item> items = <_Item>[];
    final List<String> waiting = <String>[]; // pieces seen before 1st amount
    for (final String piece in pieces) {
      final AmountMatch? amount = AmountExtractor.best(piece);
      if (amount == null) {
        if (items.isEmpty) {
          waiting.add(piece); // "lunch and coffee 850" → glue forward
        } else {
          items.last = items.last.withExtra(piece); // "850 lunch and coffee"
        }
        continue;
      }
      final String rest =
          '${piece.substring(0, amount.start)} ${piece.substring(amount.end)}';
      items.add(
        _Item(
          text: piece,
          amount: amount,
          words: <String>[...waiting, _clean(rest)],
        ),
      );
      waiting.clear();
    }
    return items;
  }

  /// Removes action words from both ends: "paid for lunch" → "lunch".
  static String _clean(String s) {
    final List<String> words = s
        .split(' ')
        .where((String w) => w.isNotEmpty)
        .toList();
    while (words.isNotEmpty && _edgeFillers.contains(words.first)) {
      words.removeAt(0);
    }
    while (words.isNotEmpty && _edgeFillers.contains(words.last)) {
      words.removeLast();
    }
    return words.join(' ');
  }
}

/// One item while parsing: its text, amount and description parts.
class _Item {
  _Item({required this.text, required this.amount, required this.words});

  final String text;
  final AmountMatch amount;
  final List<String> words;

  /// Description: the parts joined with "and", empty parts skipped.
  String get description => words
      .map(ExpenseParser._clean)
      .where((String w) => w.isNotEmpty)
      .join(' and ');

  _Item withExtra(String piece) =>
      _Item(text: '$text $piece', amount: amount, words: <String>[...words, piece]);
}
