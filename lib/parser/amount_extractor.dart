import 'package:meta/meta.dart';

/// Where an amount was found inside a piece of (normalised) text.
@immutable
class AmountMatch {
  /// Creates a match covering `text.substring(start, end)`.
  const AmountMatch({
    required this.start,
    required this.end,
    required this.minor,
    required this.hasCurrency,
  });

  /// Index of the first character of the match.
  final int start;

  /// Index just after the last character of the match.
  final int end;

  /// The amount in minor units (Rs 850.50 → 85050).
  final int minor;

  /// True when a currency word was next to the number ("rs 300",
  /// "300 rupees"), which makes it very likely to be *the* amount.
  final bool hasCurrency;
}

/// Step 2 of parsing: find the money amount in one item of text.
abstract final class AmountExtractor {
  /// An optional currency word, a number with optional decimals, then an
  /// optional currency word. Groups: 1 = currency before, 2 = number,
  /// 3 = currency after. `(?<![\w.])` stops us matching digits that are
  /// part of a word such as "covid19".
  static final RegExp _pattern = RegExp(
    r'(?:\b(rs)\s)?(?<![\w.])(\d+(?:\.\d+)?)(?:\s?(rupees|rupee|rs|bucks)\b)?',
  );

  /// Every number in [text], in order.
  static List<AmountMatch> findAll(String text) => <AmountMatch>[
    for (final RegExpMatch m in _pattern.allMatches(text))
      AmountMatch(
        start: m.start,
        end: m.end,
        minor: (double.parse(m[2]!) * 100).round(),
        hasCurrency: m[1] != null || m[3] != null,
      ),
  ];

  /// The most likely amount in [text], or null if there is no number.
  ///
  /// Rules, in order:
  /// 1. a number written with a currency ("paid rs 80 for 200 grams") wins;
  /// 2. otherwise the **largest** number ("2 coffees for 300" → 300),
  ///    because quantities are usually smaller than prices.
  static AmountMatch? best(String text) {
    final List<AmountMatch> all = findAll(text)
        .where((AmountMatch m) => m.minor > 0)
        .toList();
    if (all.isEmpty) return null;
    final List<AmountMatch> tagged = all
        .where((AmountMatch m) => m.hasCurrency)
        .toList();
    final List<AmountMatch> candidates = tagged.isNotEmpty ? tagged : all;
    return candidates.reduce(
      (AmountMatch a, AmountMatch b) => b.minor > a.minor ? b : a,
    );
  }
}
