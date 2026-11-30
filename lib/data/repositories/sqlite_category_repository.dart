import 'package:sqflite/sqflite.dart';

import '../../models/category.dart';
import '../daos/category_dao.dart';
import '../daos/expense_dao.dart';
import '../data_exceptions.dart';
import '../database_helper.dart';
import 'category_repository.dart';

/// [CategoryRepository] stored in SQLite.
class SqliteCategoryRepository implements CategoryRepository {
  /// Creates the repository.
  SqliteCategoryRepository(this._helper);

  final DatabaseHelper _helper;

  @override
  Future<List<Category>> getAll() async =>
      CategoryDao(await _helper.database).getAll();

  @override
  Future<Category?> getById(int id) async =>
      CategoryDao(await _helper.database).getById(id);

  @override
  Future<Category?> getByName(String name) async =>
      CategoryDao(await _helper.database).getByName(name);

  @override
  Future<Category> add(Category category) async {
    final Category clean = _clean(category);
    try {
      final int id = await CategoryDao(await _helper.database).insert(clean);
      return clean.copyWith(id: id);
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        throw InvalidDataException('A category "${clean.name}" already exists');
      }
      rethrow;
    }
  }

  @override
  Future<Category> update(Category category) async {
    final Category clean = _clean(category);
    try {
      final int rows = await CategoryDao(
        await _helper.database,
      ).update(clean);
      if (rows == 0) throw NotFoundException('Category ${category.id}');
      return clean;
    } on DatabaseException catch (e) {
      if (e.isUniqueConstraintError()) {
        throw InvalidDataException('A category "${clean.name}" already exists');
      }
      rethrow;
    }
  }

  @override
  Future<void> delete(int id) async {
    final Database db = await _helper.database;
    await db.transaction((Transaction txn) async {
      final Category? category = await CategoryDao(txn).getById(id);
      if (category == null) throw NotFoundException('Category $id');
      // Check first so we can give a friendly message. The foreign key
      // (ON DELETE RESTRICT) would refuse anyway – a second safety net.
      if (await ExpenseDao(txn).countForCategory(id) > 0) {
        throw CategoryInUseException(category.name);
      }
      await CategoryDao(txn).delete(id);
    });
  }

  /// Trims the name and normalises keywords before saving.
  Category _clean(Category category) {
    final String name = category.name.trim();
    if (name.isEmpty) {
      throw const InvalidDataException('Category name cannot be empty');
    }
    return category.copyWith(
      name: name,
      keywords: Category.splitKeywords(category.keywords.join(',')),
    );
  }
}
