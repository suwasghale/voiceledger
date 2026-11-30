import 'package:meta/meta.dart';

import 'money.dart';
import 'payment_method.dart';

/// The data needed to *create* an expense, before it has an id, a UUID or
/// timestamps (the repository adds those when it saves).
///
/// The voice parser and the manual form both produce drafts.
@immutable
class ExpenseDraft {
  /// Creates a draft.
  const ExpenseDraft({
    required this.amount,
    required this.categoryId,
    required this.dateTime,
    this.description = '',
    this.paidByPersonId,
    this.paymentMethod = PaymentMethod.cash,
    this.lat,
    this.lng,
    this.photoPath,
    this.isRecurring = false,
    this.shares = const <int, int>{},
  });

  /// How much was spent (must be more than zero).
  final Money amount;

  /// Category foreign key.
  final int categoryId;

  /// When the money was spent.
  final DateTime dateTime;

  /// Free text.
  final String description;

  /// Who paid; null = me.
  final int? paidByPersonId;

  /// Cash, card, wallet or bank.
  final PaymentMethod paymentMethod;

  /// Location latitude, if known.
  final double? lat;

  /// Location longitude, if known.
  final double? lng;

  /// Receipt photo path, if any.
  final String? photoPath;

  /// "Every month".
  final bool isRecurring;

  /// Other people's shares: person id → share in minor units.
  final Map<int, int> shares;
}
