import 'package:meta/meta.dart';

/// An amount of money stored as a whole number of *minor units*.
///
/// Why not `double`? Binary floating point cannot store most decimal
/// fractions exactly: `0.1 + 0.2 == 0.30000000000000004` in Dart. For money
/// that means rounding errors that add up. So Rs 850.50 is stored as the
/// integer `85050` (paisa) and all maths is done with integers.
///
/// [Money] is a *value class*: it is immutable, and two objects with the
/// same amount and currency are equal (`==`). It also overloads the `+`,
/// `-` and `*` operators so code can read like normal arithmetic.
@immutable
class Money implements Comparable<Money> {
  /// Creates an amount from minor units, e.g. `Money(85050)` = Rs 850.50.
  const Money(this.minor, {this.currency = defaultCurrency});

  /// Creates an amount from major units, e.g. `Money.fromMajor(850.5)`.
  ///
  /// The value is rounded to the nearest minor unit.
  factory Money.fromMajor(num major, {String currency = defaultCurrency}) {
    return Money((major * minorPerMajor).round(), currency: currency);
  }

  /// A zero amount in [currency].
  const Money.zero({this.currency = defaultCurrency}) : minor = 0;

  /// ISO 4217 code of the Nepalese rupee, the app's default currency.
  static const String defaultCurrency = 'NPR';

  /// Minor units per major unit (100 paisa = 1 rupee; 100 cents = 1 dollar).
  static const int minorPerMajor = 100;

  /// The amount in minor units (paisa, cents…). Can be negative.
  final int minor;

  /// ISO 4217 currency code, e.g. `NPR`, `USD`.
  final String currency;

  /// The amount in major units as a `double`, for display only.
  double get major => minor / minorPerMajor;

  /// True when the amount is exactly zero.
  bool get isZero => minor == 0;

  /// True when the amount is below zero (e.g. "you owe").
  bool get isNegative => minor < 0;

  /// Adds two amounts of the same currency.
  Money operator +(Money other) {
    _checkSameCurrency(other);
    return Money(minor + other.minor, currency: currency);
  }

  /// Subtracts [other] (same currency) from this amount.
  Money operator -(Money other) {
    _checkSameCurrency(other);
    return Money(minor - other.minor, currency: currency);
  }

  /// The same amount with the opposite sign.
  Money operator -() => Money(-minor, currency: currency);

  /// Multiplies by a whole number, e.g. `price * 3`.
  Money operator *(int factor) => Money(minor * factor, currency: currency);

  /// True when this is more than [other] (same currency).
  bool operator >(Money other) => compareTo(other) > 0;

  /// True when this is less than [other] (same currency).
  bool operator <(Money other) => compareTo(other) < 0;

  /// True when this is at least [other] (same currency).
  bool operator >=(Money other) => compareTo(other) >= 0;

  /// True when this is at most [other] (same currency).
  bool operator <=(Money other) => compareTo(other) <= 0;

  /// Splits this amount into [parts] shares that add up *exactly* to it.
  ///
  /// Rs 100.00 split 3 ways is 33.34 + 33.33 + 33.33: the leftover paisa go
  /// to the first shares, so no money is lost or created by rounding.
  List<Money> allocate(int parts) {
    if (parts <= 0) {
      throw ArgumentError.value(parts, 'parts', 'must be at least 1');
    }
    final int base = minor ~/ parts; // integer division
    final int remainder = minor.remainder(parts);
    return <Money>[
      for (int i = 0; i < parts; i++)
        Money(
          base + (i < remainder.abs() ? remainder.sign : 0),
          currency: currency,
        ),
    ];
  }

  void _checkSameCurrency(Money other) {
    if (other.currency != currency) {
      throw ArgumentError(
        'Cannot combine $currency and ${other.currency} amounts',
      );
    }
  }

  @override
  int compareTo(Money other) {
    _checkSameCurrency(other);
    return minor.compareTo(other.minor);
  }

  @override
  bool operator ==(Object other) =>
      other is Money && other.minor == minor && other.currency == currency;

  @override
  int get hashCode => Object.hash(minor, currency);

  /// Plain text like `NPR 850.50`. User-facing formatting (Rs 850.50,
  /// thousands separators) is done by the UI with the `intl` package.
  @override
  String toString() {
    final String sign = minor < 0 ? '-' : '';
    final int abs = minor.abs();
    final String cents = (abs % minorPerMajor).toString().padLeft(2, '0');
    return '$currency $sign${abs ~/ minorPerMajor}.$cents';
  }
}
