import 'package:material_ui/material_ui.dart';

/// A round avatar with a person's initials ("Aarav Kc" → "AK").
///
/// The colour is picked from the name, so the same person always gets the
/// same colour without storing anything.
class PersonAvatar extends StatelessWidget {
  /// Creates the avatar.
  const PersonAvatar({required this.name, this.radius = 20, super.key});

  /// The person's name.
  final String name;

  /// Circle radius.
  final double radius;

  static const List<Color> _palette = <Color>[
    Color(0xFF1565C0), Color(0xFF2E7D32), Color(0xFFEF6C00),
    Color(0xFF6A1B9A), Color(0xFFC2185B), Color(0xFF00838F),
    Color(0xFF5D4037), Color(0xFF283593),
  ];

  /// "aarav kc" → "AK"; "Sita" → "S".
  static String initials(String name) => name
      .trim()
      .split(RegExp(r'\s+'))
      .where((String w) => w.isNotEmpty)
      .take(2)
      .map((String w) => w[0].toUpperCase())
      .join();

  @override
  Widget build(BuildContext context) {
    // Same name → same number → same colour every time. (A small hash we
    // compute ourselves: String.hashCode may change between Dart versions.)
    final int hash = name.toLowerCase().codeUnits.fold(
      0,
      (int h, int c) => (h * 31 + c) & 0x7fffffff,
    );
    final Color color = _palette[hash % _palette.length];
    return CircleAvatar(
      radius: radius,
      backgroundColor: color,
      child: Text(
        initials(name),
        style: TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
          fontSize: radius * 0.8,
        ),
      ),
    );
  }
}
