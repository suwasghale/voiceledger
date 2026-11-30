import 'dart:async';

import 'package:voiceledger/services/accelerometer_service.dart';
import 'package:voiceledger/services/app_services.dart';
import 'package:voiceledger/services/launch_actions.dart';
import 'package:voiceledger/services/location_service.dart';
import 'package:voiceledger/services/reminder_service.dart';

import 'fake_share_service.dart';
import 'fake_speech_service.dart';

/// Accelerometer the test drives with [emit]; [listening] shows whether
/// the app currently wants readings (sensor "on").
class FakeAccelerometer implements AccelerometerService {
  late final StreamController<AccelSample> _c =
      StreamController<AccelSample>.broadcast(
        onListen: () => listening = true,
        onCancel: () => listening = false,
      );

  /// True while someone listens.
  bool listening = false;

  /// Pretend the sensor sent a reading.
  void emit(AccelSample s) => _c.add(s);

  @override
  Stream<AccelSample> get samples => _c.stream;
}

/// Location answers set by the test.
class FakeLocationService implements LocationService {
  /// Creates the fake.
  FakeLocationService({this.position, this.allow = true});

  /// What [current] returns.
  GeoPoint? position;

  /// What the permission dialog answers.
  bool allow;

  /// How many times permission was requested.
  int requests = 0;

  @override
  Future<bool> hasPermission() async => allow;

  @override
  Future<bool> requestPermission() async {
    requests++;
    return allow;
  }

  @override
  Future<GeoPoint?> current({Duration timeout = Duration.zero}) async =>
      position;
}

/// Records reminder calls.
class FakeReminderService implements ReminderService {
  /// Calls made, e.g. `schedule 20:0`, `cancel`, `showNow`.
  final List<String> calls = <String>[];

  /// What the notification permission dialog answers.
  bool allow = true;

  @override
  Future<bool> requestPermission() async {
    calls.add('requestPermission');
    return allow;
  }

  @override
  Future<void> schedule({required int hour, required int minute}) async =>
      calls.add('schedule $hour:$minute');

  @override
  Future<void> cancel() async => calls.add('cancel');

  @override
  Future<void> showNow() async => calls.add('showNow');
}

/// Launch actions controlled by the test.
class FakeLaunchActions implements LaunchActions {
  /// The action returned once by [initialAction].
  String? initial;

  final StreamController<String> _c = StreamController<String>.broadcast();

  /// Pretend a notification was tapped while the app was open.
  void emit(String action) => _c.add(action);

  @override
  Future<String?> initialAction() async {
    final String? a = initial;
    initial = null;
    return a;
  }

  @override
  Stream<String> get actions => _c.stream;
}

/// All fakes together, so a test can inspect any of them.
class FakeServices {
  /// Creates fresh fakes (any can be replaced).
  FakeServices({
    FakeShareService? share,
    FakeSpeechService? speech,
    FakeAccelerometer? accelerometer,
    FakeLocationService? location,
    FakeReminderService? reminders,
    FakeLaunchActions? launch,
  }) : share = share ?? FakeShareService(),
       speech = speech ?? FakeSpeechService(),
       accelerometer = accelerometer ?? FakeAccelerometer(),
       location = location ?? FakeLocationService(),
       reminders = reminders ?? FakeReminderService(),
       launch = launch ?? FakeLaunchActions();

  /// Share fake.
  final FakeShareService share;

  /// Speech fake.
  final FakeSpeechService speech;

  /// Accelerometer fake.
  final FakeAccelerometer accelerometer;

  /// Location fake.
  final FakeLocationService location;

  /// Reminder fake.
  final FakeReminderService reminders;

  /// Launch-actions fake.
  final FakeLaunchActions launch;

  /// The bundle the app expects.
  AppServices get app => AppServices(
    share: share,
    speech: speech,
    accelerometer: accelerometer,
    location: location,
    reminders: reminders,
    launch: launch,
  );
}
