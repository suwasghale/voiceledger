import 'package:meta/meta.dart';

/// An expense category such as Food or Transport (table `category`).
///
/// [keywords] are the words the voice parser looks for: if a sentence says
/// "taxi", the expense goes into the category whose keywords contain "taxi".
/// The user can edit them in Settings.
@immutable
class Category {
  /// Creates a category. [id] is null until it is saved in the database.
  const Category({
    required this.name,
    required this.color,
    required this.icon,
    this.keywords = const <String>[],
    this.id,
  });

  /// Rebuilds a category from a database row (`Map` of column → value).
  factory Category.fromMap(Map<String, Object?> map) {
    return Category(
      id: map['id'] as int?,
      name: map['name'] as String,
      color: map['color'] as int,
      icon: map['icon'] as String,
      keywords: splitKeywords(map['keywords'] as String? ?? ''),
    );
  }

  /// Primary key, or null for a category that is not saved yet.
  final int? id;

  /// Display name, unique (case-insensitive), e.g. `Food`.
  final String name;

  /// Colour as a 32-bit ARGB integer, e.g. `0xFFE57373`.
  final int color;

  /// Name of a Material icon, e.g. `restaurant` (mapped to an icon in the UI).
  final String icon;

  /// Lower-case trigger words for the voice parser.
  final List<String> keywords;

  /// Converts to a database row. Keywords are stored as one
  /// comma-separated text column, e.g. `lunch,dinner,coffee`.
  Map<String, Object?> toMap() => <String, Object?>{
    if (id != null) 'id': id,
    'name': name,
    'color': color,
    'icon': icon,
    'keywords': keywords.join(','),
  };

  /// Returns a copy with some fields changed (models are immutable).
  Category copyWith({
    int? id,
    String? name,
    int? color,
    String? icon,
    List<String>? keywords,
  }) {
    return Category(
      id: id ?? this.id,
      name: name ?? this.name,
      color: color ?? this.color,
      icon: icon ?? this.icon,
      keywords: keywords ?? this.keywords,
    );
  }

  /// Splits `"Lunch, dinner ,,coffee"` into `[lunch, dinner, coffee]`:
  /// trimmed, lower-case, no empty entries, no duplicates.
  static List<String> splitKeywords(String text) => text
      .split(',')
      .map((String k) => k.trim().toLowerCase())
      .where((String k) => k.isNotEmpty)
      .toSet()
      .toList();

  @override
  bool operator ==(Object other) =>
      other is Category &&
      other.id == id &&
      other.name == name &&
      other.color == color &&
      other.icon == icon &&
      _listEquals(other.keywords, keywords);

  @override
  int get hashCode => Object.hash(id, name, color, icon, Object.hashAll(keywords));

  @override
  String toString() => 'Category($id, $name)';
}

bool _listEquals(List<String> a, List<String> b) {
  if (a.length != b.length) return false;
  for (int i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
