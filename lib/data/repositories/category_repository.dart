import '../../models/category.dart';

/// Everything the app can do with categories.
abstract interface class CategoryRepository {
  /// All categories in display order.
  Future<List<Category>> getAll();

  /// One category, or null.
  Future<Category?> getById(int id);

  /// Finds a category by name (case-insensitive), or null.
  Future<Category?> getByName(String name);

  /// Saves a new category; throws `InvalidDataException` for an empty or
  /// duplicate name.
  Future<Category> add(Category category);

  /// Saves changes (name, colour, icon, keywords).
  Future<Category> update(Category category);

  /// Deletes a category; throws `CategoryInUseException` while expenses
  /// still use it.
  Future<void> delete(int id);
}
