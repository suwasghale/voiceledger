import '../../models/person.dart';

/// Everything the app can do with people.
abstract interface class PersonRepository {
  /// Everyone, alphabetically.
  Future<List<Person>> getAll();

  /// One person, or null.
  Future<Person?> getById(int id);

  /// Finds a person by name (case-insensitive), or null.
  Future<Person?> findByName(String name);

  /// Returns the person called [name], creating them if needed.
  /// Used when the voice parser hears "split with Aarav".
  Future<Person> findOrCreate(String name);

  /// Saves a new person (a UUID is created for them).
  Future<Person> add({required String name, String? phone, String? email});

  /// Saves changes to a person.
  Future<Person> update(Person person);

  /// Deletes a person; throws `PersonHasSplitsException` while they still
  /// share expenses. Expenses they *paid* become "paid by me".
  Future<void> delete(int id);
}
