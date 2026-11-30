import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voiceledger/data/app_repositories.dart';
import 'package:voiceledger/models/expense.dart';
import 'package:voiceledger/providers/settings_provider.dart';
import 'package:voiceledger/services/accelerometer_service.dart';
import 'package:voiceledger/services/speech_service.dart';
import 'package:voiceledger/utils/shake_detector.dart';
import 'package:voiceledger/widgets/capture_sheet.dart';

import '../fakes/fake_services.dart';
import '../fakes/memory_settings_store.dart';
import '../helpers/test_app.dart';

/// Shake-to-log, notification taps, reminder sync and location on save.
void main() {
  final DateTime now = DateTime(2026, 11, 30, 18);
  late FakeServices services;
  late SettingsProvider settings;

  setUp(() {
    services = FakeServices();
    settings = SettingsProvider(MemorySettingsStore());
  });

  Future<AppRepositories> start(WidgetTester tester) async {
    useScreen(tester, const Size(400, 900));
    return pumpApp(tester, services: services, settings: settings, now: now);
  }

  /// Two strong jolts 300 ms apart.
  Future<void> shake(WidgetTester tester) async {
    const double g = ShakeDetector.gravity;
    services.accelerometer
      ..emit(const AccelSample(3 * g, 0, 0, 10000))
      ..emit(const AccelSample(3 * g, 0, 0, 10300));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
  }

  testWidgets('shake opens voice capture only when the setting is on', (
    WidgetTester tester,
  ) async {
    await start(tester);
    expect(services.accelerometer.listening, isFalse); // sensor off

    await settings.setShakeToLog(true);
    await tester.pump();
    expect(services.accelerometer.listening, isTrue); // sensor on

    await shake(tester);
    expect(find.byType(CaptureSheet), findsOneWidget);
    expect(services.speech.calls, contains('start:en-IN'));

    // Another shake while the sheet is open does not open a second one.
    await shake(tester);
    expect(find.byType(CaptureSheet), findsOneWidget);
  });

  testWidgets('going to the background switches the sensor off', (
    WidgetTester tester,
  ) async {
    await settings.setShakeToLog(true);
    await start(tester);
    expect(services.accelerometer.listening, isTrue);

    // Real Android order: resumed → inactive → hidden → paused, and back.
    for (final AppLifecycleState s in <AppLifecycleState>[
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    expect(services.accelerometer.listening, isFalse);

    for (final AppLifecycleState s in <AppLifecycleState>[
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(s);
    }
    await tester.pump();
    expect(services.accelerometer.listening, isTrue);
  });

  testWidgets('a shake on another page does not interrupt it', (
    WidgetTester tester,
  ) async {
    await settings.setShakeToLog(true);
    await start(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    await shake(tester);
    expect(find.byType(CaptureSheet), findsNothing);
  });

  testWidgets('tapping the reminder notification opens voice capture', (
    WidgetTester tester,
  ) async {
    await start(tester);
    services.launch.emit('voice'); // app already open
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byType(CaptureSheet), findsOneWidget);
  });

  testWidgets('a notification tap on another page goes Home and opens voice',
      (WidgetTester tester) async {
    await start(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    services.launch.emit('voice');
    await tester.pumpAndSettle();
    expect(find.text('Default monthly budget'), findsNothing); // left Settings
    expect(find.byType(CaptureSheet), findsOneWidget);
  });

  testWidgets('…also when the tap STARTED the app (initial action)', (
    WidgetTester tester,
  ) async {
    services.launch.initial = 'voice';
    await start(tester);
    expect(find.byType(CaptureSheet), findsOneWidget);
  });

  testWidgets('the Android alarm follows the reminder setting', (
    WidgetTester tester,
  ) async {
    await start(tester);
    expect(services.reminders.calls, <String>['cancel']); // off at start

    await settings.setReminderEnabled(true);
    await tester.pump();
    expect(services.reminders.calls.last, 'schedule 20:0');

    await settings.setReminderTime(const TimeOfDay(hour: 21, minute: 15));
    await tester.pump();
    expect(services.reminders.calls.last, 'schedule 21:15');

    await settings.setReminderEnabled(false);
    await tester.pump();
    expect(services.reminders.calls.last, 'cancel');
  });

  testWidgets('with "Save location" on, a voice expense keeps where it was', (
    WidgetTester tester,
  ) async {
    services.location.position = (lat: 27.7172, lng: 85.324, accuracy: 10);
    await settings.setSaveLocation(true);
    final AppRepositories repos = await start(tester);

    await tester.tap(find.text('Speak'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    services.speech
      ..emit(const SpeechReady())
      ..emit(const SpeechFinal('momo 300'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    final Expense e = (await repos.expenses.list()).single;
    expect(e.lat, 27.7172);
    expect(e.lng, 85.324);
  });

  testWidgets('with "Save location" off, no location is stored', (
    WidgetTester tester,
  ) async {
    services.location.position = (lat: 27.7, lng: 85.3, accuracy: 10);
    final AppRepositories repos = await start(tester);
    await tester.tap(find.text('Speak'));
    await tester.pumpAndSettle(); // let the sheet finish sliding in
    await tester.tap(find.text('Type instead'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'tea 40');
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect((await repos.expenses.list()).single.hasLocation, isFalse);
  });

  group('Settings switches ask Android first', () {
    Future<void> openSettings(WidgetTester tester) async {
      useScreen(tester, const Size(420, 1600));
      await pumpApp(tester, services: services, settings: settings, now: now);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
    }

    testWidgets('location allowed → switch on', (WidgetTester tester) async {
      await openSettings(tester);
      await tester.tap(find.text('Save location with expenses'));
      await tester.pumpAndSettle();
      expect(services.location.requests, 1);
      expect(settings.saveLocation, isTrue);
    });

    testWidgets('location refused → stays off with a message', (
      WidgetTester tester,
    ) async {
      services.location.allow = false;
      await openSettings(tester);
      await tester.tap(find.text('Save location with expenses'));
      await tester.pumpAndSettle();
      expect(settings.saveLocation, isFalse);
      expect(find.text('Location permission was not given.'), findsOneWidget);
    });

    testWidgets('notifications refused → reminder stays off', (
      WidgetTester tester,
    ) async {
      services.reminders.allow = false;
      await openSettings(tester);
      await tester.tap(find.text('Daily reminder'));
      await tester.pumpAndSettle();
      expect(settings.reminderEnabled, isFalse);
      expect(
        find.text('Notifications are blocked for VoiceLedger.'),
        findsOneWidget,
      );
    });

    testWidgets('test reminder button shows a notification now', (
      WidgetTester tester,
    ) async {
      await settings.setReminderEnabled(true);
      await openSettings(tester);
      await tester.tap(find.text('Send a test reminder now'));
      await tester.pump();
      expect(services.reminders.calls, contains('showNow'));
    });
  });
}
