import '../models/category.dart';

/// The nine categories created when the database is first made.
///
/// Keywords are the words the voice parser matches (Phase 3); users can
/// edit them later in Settings. Colours are ARGB integers (0xAARRGGBB).
abstract final class SeedData {
  /// Name of the fallback category used when no keyword matches.
  static const String otherCategoryName = 'Other';

  /// Default categories, in display order.
  static const List<Category> categories = <Category>[
    Category(
      name: 'Food',
      color: 0xFFEF6C00,
      icon: 'restaurant',
      keywords: <String>[
        'food', 'lunch', 'dinner', 'breakfast', 'coffee', 'tea', 'snack',
        'snacks', 'momo', 'restaurant', 'pizza', 'burger', 'cafe', 'meal',
      ],
    ),
    Category(
      name: 'Groceries',
      color: 0xFF2E7D32,
      icon: 'shopping_cart',
      keywords: <String>[
        'groceries', 'grocery', 'vegetables', 'veggies', 'fruit', 'fruits',
        'milk', 'rice', 'eggs', 'supermarket', 'mart',
      ],
    ),
    Category(
      name: 'Transport',
      color: 0xFF1565C0,
      icon: 'directions_bus',
      keywords: <String>[
        'transport', 'taxi', 'bus', 'fuel', 'petrol', 'diesel', 'uber',
        'pathao', 'indrive', 'ride', 'parking', 'microbus', 'train', 'flight',
      ],
    ),
    Category(
      name: 'Rent',
      color: 0xFF6A1B9A,
      icon: 'home',
      keywords: <String>['rent', 'house rent', 'room rent', 'flat'],
    ),
    Category(
      name: 'Bills',
      color: 0xFF00838F,
      icon: 'receipt_long',
      keywords: <String>[
        'bill', 'bills', 'electricity', 'water', 'internet', 'wifi',
        'recharge', 'top up', 'topup', 'phone bill', 'gas',
      ],
    ),
    Category(
      name: 'Shopping',
      color: 0xFFC2185B,
      icon: 'shopping_bag',
      keywords: <String>[
        'shopping', 'clothes', 'shoes', 'shirt', 'gift', 'electronics',
        'daraz', 'amazon',
      ],
    ),
    Category(
      name: 'Health',
      color: 0xFFD32F2F,
      icon: 'medical_services',
      keywords: <String>[
        'health', 'medicine', 'medicines', 'doctor', 'hospital', 'pharmacy',
        'clinic', 'gym', 'dentist',
      ],
    ),
    Category(
      name: 'Entertainment',
      color: 0xFF5E35B1,
      icon: 'movie',
      keywords: <String>[
        'entertainment', 'movie', 'movies', 'cinema', 'netflix', 'spotify',
        'game', 'games', 'concert', 'party',
      ],
    ),
    Category(
      name: otherCategoryName,
      color: 0xFF757575,
      icon: 'category',
    ),
  ];
}
