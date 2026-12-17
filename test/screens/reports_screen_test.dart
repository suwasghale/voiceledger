import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voiceledger/data/app_repositories.dart';

import '../helpers/test_app.dart';
import '../helpers/test_database.dart';

void main() {
  testWidgets('keyboard to recap, linked purchase and saved trip archive', (
    tester,
  ) async {
    useScreen(tester, const Size(390, 844));
    final db = newTestDatabase();
    final calls = <MethodCall>[];
    const channel = MethodChannel('voiceledger/ledger');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await pumpApp(tester, repositories: AppRepositories.sqlite(db));
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.byTooltip('Quick add'));
    await tap(find.text('chiya pachas'));
    await tap(find.text('Save'));
    await tap(find.byTooltip('Reports & trips'));
    expect(find.text('My share'), findsOneWidget);
    expect(find.text('Rs 50'), findsNWidgets(3));
    await tap(find.byTooltip('Previous week'));
    expect(find.text('No expenses this week'), findsOneWidget);
    await tap(find.byTooltip('Next week'));
    await tap(find.text('New trip'));
    await tester.enterText(find.byType(TextFormField).first, 'Langtang');
    await tester.enterText(find.byType(TextFormField).last, '300');
    await tap(find.text('Save'));
    await tap(find.text('Langtang'));
    await tap(find.text('Link an expense'));
    await tap(find.text('tea'));
    await tap(find.widgetWithText(SimpleDialogOption, 'Advance'));
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Rs 250'), findsNWidgets(2));
    await tap(find.text('Save statement & receipts (.zip)'));
    expect(
      (calls.last.arguments as Map<Object?, Object?>)['text'],
      contains('Langtang'),
    );
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(find.text('Export expenses as CSV'));
    await tap(find.text('Save ledger backup'));
    expect(calls, hasLength(3));
    await db.close();
  });
}
