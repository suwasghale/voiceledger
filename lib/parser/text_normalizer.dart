/// Step 1 of parsing: turn messy spoken text into one predictable format.
///
/// Speech recognisers and people write the same thing in many ways:
/// "Rs. 1,200", "rs1200", "1.2k", "one thousand two hundred". After
/// normalising, all of them look like `rs 1200` / `1200`, so the later
/// steps only need to understand one format.
library;

import 'nepali.dart';

/// Normalises a sentence (see the library comment above).
abstract final class TextNormalizer {
  /// Returns [input] lower-cased and cleaned up:
  /// * thousands separators removed (`1,200` → `1200`, `1,00,000` → `100000`);
  /// * currency marks unified (`Rs.`, `NPR`, `₨`, `रु` → `rs`);
  /// * `k`, `thousand`, `lakh` multipliers applied (`1.5k` → `1500`);
  /// * number words turned into digits (`five hundred` → `500`);
  /// * full stops (not decimal points) turned into commas, which later
  ///   act as separators between items;
  /// * spaces around commas/semicolons made consistent.
  static String normalize(String input) {
    String t = Nepali.translate(input.toLowerCase()).replaceAll('₹', ' rs ');

    // Currency symbols → "rs". `/-` is the Indian/Nepali "only" suffix.
    t = t.replaceAll('₨', ' rs ').replaceAll(RegExp(r'रु(?![ऀ-ॿ])'), ' rs ');
    t = t.replaceAll('/-', ' ');

    // Commas *between digits* are thousands separators, not list commas.
    // (?<=\d) and (?=\d) are look-behind/look-ahead: "a digit before/after".
    t = t.replaceAll(RegExp(r'(?<=\d),(?=\d)'), '');

    // "rs." / "rs:" / "npr" / "npr." → "rs " (also "rs300" → "rs 300").
    // (?![a-z]) = "not followed by a letter", so words like "rsvp" are
    // left alone but "rs300" still matches.
    t = t.replaceAllMapped(
      RegExp(r'\b(?:rs|npr)(?![a-z])\s*[.:]?\s*'),
      (Match m) => ' rs ',
    );

    // A full stop that is not a decimal point ends a clause → comma.
    t = t.replaceAll(RegExp(r'\.(?!\d)|(?<!\d)\.'), ',');

    // Put spaces around separators so they become separate tokens.
    t = t.replaceAllMapped(RegExp(r'\s*([,;&])\s*'), (Match m) => ' ${m[1]} ');

    // "1.5k" / "2 k" → 1500 / 2000.
    t = t.replaceAllMapped(
      RegExp(r'(\d+(?:\.\d+)?)\s?k\b'),
      (Match m) => _formatNumber(double.parse(m[1]!) * 1000),
    );

    t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
    return NumberWords.replaceInText(t);
  }

  /// `1500.0` → `1500`, `1234.5` → `1234.5`.
  static String _formatNumber(num value) =>
      value == value.roundToDouble() ? value.round().toString() : '$value';
}

/// Converts English number words to digits: "two hundred and fifty" → 250.
///
/// Android's speech recogniser usually returns digits already, but not
/// always (e.g. "five hundred"), and people type words too.
abstract final class NumberWords {
  static const Map<String, int> _small = <String, int>{
    'zero': 0,
    'one': 1,
    'two': 2,
    'three': 3,
    'four': 4,
    'five': 5,
    'six': 6,
    'seven': 7,
    'eight': 8,
    'nine': 9,
    'ten': 10,
    'eleven': 11,
    'twelve': 12,
    'thirteen': 13,
    'fourteen': 14,
    'fifteen': 15,
    'sixteen': 16,
    'seventeen': 17,
    'eighteen': 18,
    'nineteen': 19,
    'twenty': 20,
    'thirty': 30,
    'forty': 40,
    'fifty': 50,
    'sixty': 60,
    'seventy': 70,
    'eighty': 80,
    'ninety': 90,
  };

  /// Big multipliers. "lakh" (100,000) is used in Nepal and India.
  static const Map<String, int> _scales = <String, int>{
    'thousand': 1000,
    'lakh': 100000,
    'lakhs': 100000,
    'million': 1000000,
  };

  static bool _isWord(String w) =>
      _small.containsKey(w) || w == 'hundred' || _scales.containsKey(w);

  static bool _isDigits(String w) => RegExp(r'^\d+(\.\d+)?$').hasMatch(w);

  /// Replaces every run of number words in [text] with its value.
  static String replaceInText(String text) {
    final List<String> words = text.split(' ');
    final List<String> out = <String>[];
    // Speech can mix digits and words within a single amount. Only
    // consume digits before a multiplier so separate bills stay separate.
    bool scaledDigits(int index) =>
        index + 1 < words.length &&
        (words[index + 1] == 'hundred' ||
            _scales.containsKey(words[index + 1])) &&
        _isDigits(words[index]);

    int i = 0;

    while (i < words.length) {
      final String word = words[i];

      if (!_isWord(word) && !scaledDigits(i)) {
        out.add(word);
        i++;
        continue;
      }

      // Read a whole run such as "two hundred and fifty".
      num total = 0; // finished thousands/lakhs
      num? current; // the part below the last scale word
      int j = i;
      while (j < words.length) {
        final String w = words[j];
        if (scaledDigits(j)) {
          current = (current ?? 0) + num.parse(w);
        } else if (_small.containsKey(w)) {
          current = (current ?? 0) + _small[w]!;
        } else if (w == 'hundred') {
          current = (current ?? 1) * 100;
        } else if (_scales.containsKey(w)) {
          total += (current ?? 1) * _scales[w]!;
          current = null;
        } else if (w == 'and' &&
            j + 1 < words.length &&
            _small.containsKey(words[j + 1]) &&
            (words[j - 1] == 'hundred' || _scales.containsKey(words[j - 1]))) {
          // "hundred AND fifty": this "and" belongs to the number, not a
          // list of items, so we skip it.
        } else {
          break;
        }
        j++;
      }
      out.add(TextNormalizer._formatNumber(total + (current ?? 0)));
      i = j;
    }
    return out.join(' ');
  }
}
