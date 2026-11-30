import 'package:material_ui/material_ui.dart';

import '../models/category.dart';

/// Turns a category's stored icon *name* and colour *number* into things
/// Flutter can draw.
///
/// The database stores `'restaurant'`, not an [IconData], because icon
/// objects cannot be saved in SQLite. The names must be listed here as
/// constants so Flutter's icon tree-shaking keeps them in release builds.
abstract final class CategoryStyle {
  static const Map<String, IconData> _icons = <String, IconData>{
    'restaurant': Icons.restaurant,
    'shopping_cart': Icons.shopping_cart,
    'directions_bus': Icons.directions_bus,
    'home': Icons.home,
    'receipt_long': Icons.receipt_long,
    'shopping_bag': Icons.shopping_bag,
    'medical_services': Icons.medical_services,
    'movie': Icons.movie,
    'category': Icons.category,
    'pets': Icons.pets,
    'school': Icons.school,
    'flight': Icons.flight,
    'fitness_center': Icons.fitness_center,
    'card_giftcard': Icons.card_giftcard,
    'savings': Icons.savings,
  };

  /// Icon names the user can choose from (Phase 6 category editor).
  static Iterable<String> get iconNames => _icons.keys;

  /// The icon for [category] (a generic icon for unknown names).
  static IconData icon(Category? category) =>
      _icons[category?.icon] ?? Icons.category;

  /// The colour for [category] (grey when unknown).
  static Color color(Category? category) =>
      Color(category?.color ?? 0xFF757575);
}
