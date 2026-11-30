// Only ChangeNotifier: foundation also defines an annotation called
// `Category`, which would clash with our model of the same name.
import 'package:flutter/foundation.dart' show ChangeNotifier;

import '../data/repositories/category_repository.dart';
import '../models/category.dart';

/// Holds the list of categories for the whole app.
///
/// A [ChangeNotifier] is an object that can tell listeners "I changed".
/// Widgets that `watch` this provider rebuild automatically when
/// [notifyListeners] is called.
class CategoryProvider extends ChangeNotifier {
  /// Creates the provider; call [load] to read the categories.
  CategoryProvider(this._repository);

  final CategoryRepository _repository;
  List<Category> _categories = const <Category>[];
  bool _loaded = false;

  /// All categories, in display order.
  List<Category> get categories => _categories;

  /// True once the first [load] finished.
  bool get isLoaded => _loaded;

  /// The category with [id], or null (e.g. before loading).
  Category? byId(int id) {
    for (final Category c in _categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  /// Reads all categories from the repository.
  Future<void> load() async {
    _categories = await _repository.getAll();
    _loaded = true;
    notifyListeners();
  }

  /// Saves new voice keywords for [category] (Settings → Keywords).
  /// The parser picks them up straight away because it reads
  /// [categories] every time it runs.
  Future<void> updateKeywords(Category category, List<String> keywords) async {
    await _repository.update(category.copyWith(keywords: keywords));
    await load();
  }
}
