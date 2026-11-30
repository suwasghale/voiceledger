import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voiceledger/data/app_repositories.dart';
import 'package:voiceledger/models/expense.dart';
import 'package:voiceledger/models/expense_draft.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/services/photo_service.dart';

import '../fakes/fake_repositories.dart';
import '../fakes/fake_services.dart';
import '../helpers/test_app.dart';

/// Receipt photos: add / remove on the details screen, attach in the
/// form, and no orphan files left behind.
void main() {
  final DateTime now = DateTime(2026, 11, 30, 18);

  Future<(AppRepositories, FakeServices)> openDetail(
    WidgetTester tester, {
    String? photoPath,
  }) async {
    useScreen(tester, const Size(400, 1000));
    final AppRepositories repos = fakeRepositories(clock: () => now);
    await repos.expenses.add(
      ExpenseDraft(
        amount: const Money(85000),
        categoryId: 1,
        dateTime: DateTime(2026, 11, 30, 13),
        description: 'lunch',
        photoPath: photoPath,
      ),
    );
    final FakeServices services = FakeServices(
      photos: FakePhotoService(nextPath: '/receipts/new.jpg'),
    );
    await pumpApp(tester, repositories: repos, services: services, now: now);
    await tester.tap(find.text('History').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lunch'));
    await tester.pumpAndSettle();
    return (repos, services);
  }

  testWidgets('add a receipt from the gallery', (WidgetTester tester) async {
    final (AppRepositories repos, FakeServices services) = await openDetail(
      tester,
    );
    expect(find.text('No receipt photo'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Choose from gallery'));
    await tester.pumpAndSettle();

    expect(services.photos.taken, <PhotoSource>[PhotoSource.gallery]);
    final Expense saved = (await repos.expenses.list()).single;
    expect(saved.photoPath, '/receipts/new.jpg');
    expect(find.text('Receipt saved'), findsOneWidget);
    expect(find.text('Replace'), findsOneWidget);
  });

  testWidgets('cancelling the camera changes nothing', (
    WidgetTester tester,
  ) async {
    final (AppRepositories repos, FakeServices services) = await openDetail(
      tester,
    );
    services.photos.nextPath = null; // user pressed Back in the camera
    await tester.tap(find.widgetWithText(TextButton, 'Add'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Take a photo'));
    await tester.pumpAndSettle();

    expect(services.photos.taken, <PhotoSource>[PhotoSource.camera]);
    expect((await repos.expenses.list()).single.photoPath, isNull);
    expect(find.text('No receipt photo'), findsOneWidget);
  });

  testWidgets('replace deletes the old file', (WidgetTester tester) async {
    final (AppRepositories repos, FakeServices services) = await openDetail(
      tester,
      photoPath: '/receipts/old.jpg',
    );
    await tester.tap(find.text('Replace'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Take a photo'));
    await tester.pumpAndSettle();

    expect((await repos.expenses.list()).single.photoPath, '/receipts/new.jpg');
    expect(services.photos.deleted, <String>['/receipts/old.jpg']);
  });

  testWidgets('remove asks first, then clears the photo and the file', (
    WidgetTester tester,
  ) async {
    final (AppRepositories repos, FakeServices services) = await openDetail(
      tester,
      photoPath: '/receipts/old.jpg',
    );
    await tester.tap(find.widgetWithText(TextButton, 'Remove'));
    await tester.pumpAndSettle();
    expect(find.text('Remove the receipt photo?'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();

    expect((await repos.expenses.list()).single.photoPath, isNull);
    expect(services.photos.deleted, <String>['/receipts/old.jpg']);
    expect(find.text('No receipt photo'), findsOneWidget);
  });

  testWidgets('tapping the thumbnail opens the full-screen viewer', (
    WidgetTester tester,
  ) async {
    await openDetail(tester, photoPath: '/receipts/old.jpg');
    await tester.tap(find.byType(Hero).last);
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
  });

  group('form', () {
    Future<(AppRepositories, FakeServices)> openForm(
      WidgetTester tester,
    ) async {
      useScreen(tester, const Size(400, 1200));
      final FakeServices services = FakeServices(
        photos: FakePhotoService(nextPath: '/receipts/form.jpg'),
      );
      final AppRepositories repos = await pumpApp(
        tester,
        services: services,
        now: now,
      );
      await tester.tap(find.byTooltip('Add expense with the form'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Receipt photo'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Take a photo'));
      await tester.pumpAndSettle();
      return (repos, services);
    }

    testWidgets('a photo attached in the form is saved with the expense', (
      WidgetTester tester,
    ) async {
      final (AppRepositories repos, FakeServices services) = await openForm(
        tester,
      );
      expect(find.text('Receipt attached'), findsOneWidget);

      await tester.enterText(find.byType(TextFormField).at(0), '500');
      await tester.tap(find.byType(DropdownButtonFormField<int>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Groceries').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save expense'));
      await tester.pumpAndSettle();

      expect(
        (await repos.expenses.list()).single.photoPath,
        '/receipts/form.jpg',
      );
      expect(services.photos.deleted, isEmpty);
    });

    testWidgets('discarding the form deletes the unused photo', (
      WidgetTester tester,
    ) async {
      final (AppRepositories repos, FakeServices services) = await openForm(
        tester,
      );
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Discard'));
      await tester.pumpAndSettle();

      expect(await repos.expenses.list(), isEmpty);
      expect(services.photos.deleted, <String>['/receipts/form.jpg']);
    });
  });
}
