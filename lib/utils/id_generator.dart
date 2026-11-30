import 'dart:math';

/// Generates random UUID version 4 strings, e.g.
/// `3f1c9e2a-7b4d-4c8e-9a51-2d6f0b7e8c13`.
///
/// Every expense and person gets a UUID when it is created *on the phone*.
/// The server uses it to recognise records it has already received, so
/// sending the same expense twice (for example after a lost connection)
/// never creates a duplicate.
///
/// Written by hand instead of adding the `uuid` package. Format from
/// RFC 9562 §5.4: https://www.rfc-editor.org/rfc/rfc9562#section-5.4
class IdGenerator {
  /// Creates a generator. Tests can pass a seeded [Random] for repeatable
  /// output; the app uses a cryptographically secure one.
  IdGenerator({Random? random}) : _random = random ?? Random.secure();

  final Random _random;

  /// Returns a new random UUID v4.
  String uuidV4() {
    // 16 random bytes = 128 bits.
    final List<int> bytes = List<int>.generate(16, (_) => _random.nextInt(256));
    // Version 4: the high 4 bits of byte 6 are 0100.
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    // Variant 10xx: the high 2 bits of byte 8 are 10.
    bytes[8] = (bytes[8] & 0x3f) | 0x80;

    final String hex = bytes
        .map((int b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20)}';
  }
}
