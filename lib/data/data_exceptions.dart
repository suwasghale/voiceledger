/// Errors thrown by the data layer, in words the UI can show.
///
/// The database reports problems as generic `DatabaseException`s with
/// SQLite messages such as "FOREIGN KEY constraint failed". Repositories
/// translate them into these specific types so screens can react properly
/// (e.g. show "This category is still used by 12 expenses").
library;

/// Base class of all data-layer errors.
sealed class DataException implements Exception {
  const DataException(this.message);

  /// Human-readable explanation.
  final String message;

  @override
  String toString() => '$runtimeType: $message';
}

/// A record with this id does not exist (or was deleted).
class NotFoundException extends DataException {
  /// Creates the error for [what] (e.g. `Expense 7`).
  const NotFoundException(String what) : super('$what was not found');
}

/// A category cannot be deleted while expenses still use it.
class CategoryInUseException extends DataException {
  /// Creates the error for [categoryName].
  const CategoryInUseException(String categoryName)
    : super('"$categoryName" is still used by some expenses');
}

/// A person cannot be deleted while they still have split expenses.
class PersonHasSplitsException extends DataException {
  /// Creates the error for [personName].
  const PersonHasSplitsException(String personName)
    : super('"$personName" still has shared expenses');
}

/// A value breaks a rule (e.g. negative amount, duplicate name).
class InvalidDataException extends DataException {
  /// Creates the error with an explanation.
  const InvalidDataException(super.message);
}
