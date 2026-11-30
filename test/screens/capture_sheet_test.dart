import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voiceledger/data/app_repositories.dart';
import 'package:voiceledger/models/expense.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/services/speech_service.dart';
import 'package:voiceledger/widgets/mic_button.dart';

import '../fakes/fake_speech_service.dart';
import '../helpers/test_app.dart';

/// Voice capture end to end, with Android's speech recogniser faked.
void main() {
  final DateTime now = DateTime(2026, 11, 30, 18);

  late FakeSpeechService speech;
  late List<String> haptics;

  setUp(() {
    speech = FakeSpeechService();
    haptics = <String>[];
    // HapticFeedback talks to the platform through SystemChannels.platform;
    // record those calls instead.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (MethodCall call) async {
      if (call.method == 'HapticFeedback.vibrate') {
        haptics.add(call.arguments as String);
      }
      return null;
    });
  });
  tearDown(
    () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null),
  );

  Future<AppRepositories> openSheet(WidgetTester tester) async {
    useScreen(tester, const Size(400, 1000));
    final AppRepositories repos = await pumpApp(
      tester,
      speech: speech,
      now: now,
    );
    await tester.tap(find.text('Speak'));
    await tester.pumpAndSettle();
    return repos;
  }

  /// Sends an event and lets the UI react (the mic keeps pulsing, so we
  /// pump fixed time steps instead of pumpAndSettle).
  Future<void> say(WidgetTester tester, SpeechEvent event) async {
    speech.emit(event);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('speak → live text and cards → final → save with haptics', (
    WidgetTester tester,
  ) async {
    final AppRepositories repos = await openSheet(tester);
    expect(speech.calls, <String>['start:en-IN']);
    expect(find.text('Opening the microphone…'), findsOneWidget);

    await say(tester, const SpeechReady());
    expect(find.textContaining('Listening'), findsOneWidget);
    final MicButton mic = tester.widget(find.byType(MicButton));
    expect(mic.listening, isTrue);
    expect(haptics, contains('HapticFeedbackType.lightImpact'));

    // Partial results already produce a card while still talking.
    await say(tester, const SpeechPartial('Paid 850 for lunch'));
    expect(find.text('Paid 850 for lunch'), findsOneWidget);
    expect(find.text('Rs 850 · lunch'), findsOneWidget);

    await say(
      tester,
      const SpeechFinal('Paid 850 for lunch and 300 on taxi'),
    );
    expect(find.text('"Paid 850 for lunch and 300 on taxi"'), findsOneWidget);
    expect(find.text('Save 2 expenses'), findsOneWidget);

    await tester.tap(find.text('Save 2 expenses'));
    await tester.pumpAndSettle();
    expect(haptics, contains('HapticFeedbackType.mediumImpact'));
    expect(find.text('Saved 2 expenses'), findsOneWidget);
    expect(await repos.expenses.list(), hasLength(2));
  });

  testWidgets('tap a card to fix it before saving', (
    WidgetTester tester,
  ) async {
    final AppRepositories repos = await openSheet(tester);
    await say(tester, const SpeechReady());
    await say(tester, const SpeechFinal('paid 850 for lunch split with aarav'));

    await tester.tap(find.text('Rs 850 · lunch'));
    await tester.pumpAndSettle();
    expect(find.text('Fix this expense'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextFormField, '850'), '900');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(find.text('Rs 900 · lunch'), findsOneWidget);

    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    final Expense saved = (await repos.expenses.list()).single;
    expect(saved.amount, const Money(90000));
    // Still split with Aarav: share is half of the corrected amount.
    expect((await repos.expenses.splitsFor(saved.id!)).single.shareMinor, 45000);
  });

  testWidgets('"didn\'t catch that" error, then tap the mic to retry', (
    WidgetTester tester,
  ) async {
    await openSheet(tester);
    await say(tester, const SpeechError('no_match'));
    expect(find.textContaining("didn't catch"), findsOneWidget);

    await tester.tap(find.byType(MicButton));
    await tester.pump();
    expect(speech.calls, <String>['start:en-IN', 'start:en-IN']);
  });

  testWidgets('permission refused shows a button to Android settings', (
    WidgetTester tester,
  ) async {
    speech.permission = false;
    await openSheet(tester);
    expect(find.text('Allow microphone in Settings'), findsOneWidget);
    await tester.tap(find.text('Allow microphone in Settings'));
    await tester.pump();
    expect(speech.calls, contains('openAppSettings'));
  });

  testWidgets('Type instead: keyboard flow with the same preview', (
    WidgetTester tester,
  ) async {
    final AppRepositories repos = await openSheet(tester);
    await tester.tap(find.text('Type instead'));
    await tester.pumpAndSettle();
    expect(speech.calls.last, 'cancel');

    await tester.enterText(find.byType(TextField), 'lunch with friends');
    await tester.pump();
    expect(find.text('No amount found yet'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'momo 300');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect((await repos.expenses.list()).single.description, 'momo');
  });

  testWidgets('tapping the mic while listening stops and waits for the result',
      (WidgetTester tester) async {
    await openSheet(tester);
    await say(tester, const SpeechReady());
    await tester.tap(find.byType(MicButton));
    await tester.pump();
    expect(speech.calls.last, 'stop');
  });
}
