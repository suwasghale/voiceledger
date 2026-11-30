import 'package:intl/intl.dart';

import '../models/money.dart';

/// Turns [Money] into text for the screen, e.g. `Rs 1,00,000` or `$4.50`.
///
/// Uses the `intl` package with the `en_IN` number pattern, which groups
/// digits the South-Asian way (1,00,000 = one lakh) – what Nepali users
/// expect.
abstract final class MoneyFormat {
  static const Map<String, String> _symbols = <String, String>{
    'NPR': 'Rs',
    'INR': '₹',
    'USD': r'$',
    'EUR': '€',
    'GBP': '£',
    'AUD': r'A$',
  };

  /// Symbol for an ISO currency code ("NPR" → "Rs"); unknown codes are
  /// shown as the code itself.
  static String symbol(String currency) => _symbols[currency] ?? currency;

  /// `Rs 850`, `Rs 850.50`, `-Rs 1,200`. Decimals are shown only when the
  /// amount has paisa, which keeps the dashboard clean.
  static String format(Money money) {
    final NumberFormat f = NumberFormat.currency(
      locale: 'en_IN',
      symbol: _spacedSymbol(money.currency),
      decimalDigits: money.minor % Money.minorPerMajor == 0 ? 0 : 2,
    );
    return f.format(money.major);
  }

  /// Short form for small spaces: `Rs 1.2L`, `Rs 15K`, `Rs 850`.
  static String compact(Money money) {
    final double value = money.major.abs();
    final String sign = money.isNegative ? '-' : '';
    final String s = _spacedSymbol(money.currency);
    String trim(double v) =>
        v.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '');
    if (value >= 100000) return '$sign$s${trim(value / 100000)}L';
    if (value >= 1000) return '$sign$s${trim(value / 1000)}K';
    return format(money);
  }

  // Letter symbols get a space ("Rs 850"); signs like $ do not ("$4").
  static String _spacedSymbol(String currency) {
    final String sym = symbol(currency);
    return RegExp(r'^[A-Za-z]').hasMatch(sym) ? '$sym ' : sym;
  }
}
