import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import 'package:voiceledger/data/data_exceptions.dart';
import 'package:voiceledger/data/database_helper.dart';
import 'package:voiceledger/data/repositories/sqlite_category_repository.dart';
import 'package:voiceledger/data/repositories/sqlite_expense_repository.dart';
import 'package:voiceledger/data/repositories/sqlite_person_repository.dart';
import 'package:voiceledger/models/expense.dart';
import 'package:voiceledger/models/expense_draft.dart';
import 'package:voiceledger/models/expense_split.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/models/person.dart';

/// Runs ON THE PHONE / EMULATOR with Android's real SQLite:
/// `flutter test integration_test/database_test.dart -d DEVICE_ID`
///
/// Uses its own file (`integration_test.db`), never the app's real data.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  late DatabaseHelper helper;
  late String path;

  setUp(() async {
    path = p.join(await getDatabasesPath(), 'integration_test.db');
    await deleteDatabase(path); // start from an empty file
    helper = DatabaseHelper(path: path);
  });

  tearDown(() async {
    await helper.close();
    await deleteDatabase(path);
  });

  testWidgets('CRUD with foreign keys on the device', (WidgetTester _) async {
    final SqliteExpenseRepository expenses = SqliteExpenseRepository(helper);
    final SqlitePersonRepository people = SqlitePersonRepository(helper);
    final int food = (await SqliteCategoryRepository(
      helper,
    ).getByName('Food'))!.id!;

    // Create
    final Person aarav = await people.add(name: 'Aarav');
    final Expense lunch = await expenses.add(
      ExpenseDraft(
        amount: const Money(85000),
        categoryId: food,
        dateTime: DateTime.now(),
        description: 'lunch',
        shares: <int, int>{aarav.id!: 42500},
      ),
    );

    // Read
    expect((await expenses.getById(lunch.id!))!.description, 'lunch');
    final List<ExpenseSplit> splits = await expenses.splitsFor(lunch.id!);
    expect(splits.single.shareMinor, 42500);

    // Update
    await expenses.update(lunch.copyWith(description: 'lunch + coffee'));
    expect((await expenses.getById(lunch.id!))!.description, 'lunch + coffee');

    // Foreign key: a person with splits cannot be deleted
    await expectLater(
      people.delete(aarav.id!),
      throwsA(isA<PersonHasSplitsException>()),
    );

    // Foreign key + transaction: unknown person → nothing saved
    await expectLater(
      expenses.add(
        ExpenseDraft(
          amount: const Money(100),
          categoryId: food,
          dateTime: DateTime.now(),
          shares: const <int, int>{9999: 50},
        ),
      ),
      throwsA(isA<InvalidDataException>()),
    );
    expect(await expenses.list(), hasLength(1));

    // Delete (soft) + Undo
    await expenses.delete(lunch.id!);
    expect(await expenses.list(), isEmpty);
    await expenses.restore(lunch.id!);
    expect(await expenses.list(), hasLength(1));

    // ON DELETE CASCADE on the device's SQLite
    final Database db = await helper.database;
    await db.delete('expense', where: 'id = ?', whereArgs: <Object?>[lunch.id]);
    expect(await expenses.splitsFor(lunch.id!), isEmpty);
  });
}
