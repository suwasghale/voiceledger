/// How an expense was paid. Chosen with Radio buttons in the expense form.
///
/// An *enhanced enum*: each value carries its own display [label].
/// The enum's [name] (`cash`, `card`…) is what we store in the database
/// and send to the API, because it never changes when labels are reworded.
enum PaymentMethod {
  /// Notes and coins.
  cash('Cash'),

  /// Debit or credit card.
  card('Card'),

  /// Mobile wallet such as eSewa or Khalti.
  wallet('Wallet'),

  /// Bank transfer / mobile banking.
  bank('Bank');

  const PaymentMethod(this.label);

  /// Text shown to the user.
  final String label;

  /// Converts a stored [name] back to a value; unknown or missing names
  /// fall back to [cash] instead of crashing on old or bad data.
  static PaymentMethod fromName(String? name) {
    for (final PaymentMethod method in values) {
      if (method.name == name) return method;
    }
    return cash;
  }
}
