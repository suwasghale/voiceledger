import 'package:flutter/services.dart';

/// The daily reminder notification. An interface so tests can fake it.
abstract interface class ReminderService {
  /// Asks to show notifications (Android 13+); true when allowed.
  Future<bool> requestPermission();

  /// Sets the daily reminder at [hour]:[minute] (replaces any earlier one).
  Future<void> schedule({required int hour, required int minute});

  /// Removes the daily reminder.
  Future<void> cancel();

  /// Shows the reminder notification right now (for testing / the demo).
  Future<void> showNow();
}

/// [ReminderService] backed by `Reminders.kt` (AlarmManager +
/// NotificationManager + a BroadcastReceiver).
class PlatformReminderService implements ReminderService {
  /// Creates the service.
  const PlatformReminderService();

  /// Must match `ReminderChannel.NAME` in Kotlin.
  static const MethodChannel channel = MethodChannel(
    'com.suwasghale.voiceledger/reminder',
  );

  @override
  Future<bool> requestPermission() async =>
      await channel.invokeMethod<bool>('requestPermission') ?? false;

  @override
  Future<void> schedule({required int hour, required int minute}) =>
      channel.invokeMethod<void>('schedule', <String, Object?>{
        'hour': hour,
        'minute': minute,
      });

  @override
  Future<void> cancel() => channel.invokeMethod<void>('cancel');

  @override
  Future<void> showNow() => channel.invokeMethod<void>('showNow');
}
