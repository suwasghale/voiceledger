import '../models/category.dart';

/// Step 4 of parsing: choose a category from the words of an item.
///
/// Each category has keywords (editable in Settings). The matcher looks
/// for them as **whole words**, so "taxi" matches "taxi home" but not
/// "taxing". Longer keywords are checked first, so "phone bill" (Bills)
/// wins over a shorter keyword inside it.
class CategoryMatcher {
  /// Builds a matcher for [categories]. [fallbackName] is used when no
  /// keyword matches (normally "Other").
  CategoryMatcher(List<Category> categories, {String fallbackName = 'Other'})
    : assert(categories.isNotEmpty, 'need at least one category'),
      _fallback = categories.firstWhere(
        (Category c) => c.name.toLowerCase() == fallbackName.toLowerCase(),
        orElse: () => categories.last,
      ),
      _rules = _buildRules(categories);

  final Category _fallback;
  final List<({String keyword, RegExp pattern, Category category})> _rules;

  /// The category to use when nothing matches.
  Category get fallback => _fallback;

  /// Makes one rule per keyword (the category name counts as a keyword
  /// too), sorted longest first.
  static List<({String keyword, RegExp pattern, Category category})>
  _buildRules(List<Category> categories) {
    final List<({String keyword, RegExp pattern, Category category})> rules =
        <({String keyword, RegExp pattern, Category category})>[];
    for (final Category c in categories) {
      final Set<String> words = <String>{c.name.toLowerCase(), ...c.keywords};
      for (final String k in words) {
        if (k.trim().isEmpty) continue;
        rules.add((
          keyword: k,
          // \b = word boundary; RegExp.escape makes "top-up" etc. literal;
          // (?:s|es)? also accepts plurals ("coffees", "taxis").
          pattern: RegExp('\\b${RegExp.escape(k.trim())}(?:s|es)?\\b'),
          category: c,
        ));
      }
    }
    rules.sort((a, b) => b.keyword.length.compareTo(a.keyword.length));
    return rules;
  }

  /// The best category for [text] (already lower-case).
  Category match(String text) {
    for (final ({String keyword, RegExp pattern, Category category}) rule
        in _rules) {
      if (rule.pattern.hasMatch(text)) return rule.category;
    }
    return _fallback;
  }
}
