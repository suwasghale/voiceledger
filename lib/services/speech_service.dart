import 'package:flutter/services.dart';

/// Something that happened during speech recognition.
///
/// A **sealed class**: every possible event is one of the subclasses below
/// and no other file can add more. That lets `switch (event)` check that we
/// handled every kind – forgetting one is a compile error, not a bug.
sealed class SpeechEvent {
  const SpeechEvent();

  /// Converts the Map sent by `SpeechChannel.kt` into an event object.
  factory SpeechEvent.fromMap(Map<Object?, Object?> map) {
    return switch (map['type']) {
      'ready' => const SpeechReady(),
      'begin' => const SpeechBegin(),
      'level' => SpeechLevel((map['rms'] as num?)?.toDouble() ?? 0),
      'partial' => SpeechPartial(map['text'] as String? ?? ''),
      'final' => SpeechFinal(map['text'] as String? ?? ''),
      'speechEnd' => const SpeechEnded(),
      'error' => SpeechError(map['code'] as String? ?? 'unknown'),
      final Object? other => SpeechError('unexpected_event_$other'),
    };
  }
}

/// The microphone is open; the user can start talking.
final class SpeechReady extends SpeechEvent {
  /// Creates the event.
  const SpeechReady();
}

/// The user started talking.
final class SpeechBegin extends SpeechEvent {
  /// Creates the event.
  const SpeechBegin();
}

/// How loud the user is right now (about -2 … 10 dB).
final class SpeechLevel extends SpeechEvent {
  /// Creates the event.
  const SpeechLevel(this.rms);

  /// Loudness in dB.
  final double rms;
}

/// Text recognised so far (changes while the user speaks).
final class SpeechPartial extends SpeechEvent {
  /// Creates the event.
  const SpeechPartial(this.text);

  /// The text so far.
  final String text;
}

/// The final text after the user stopped.
final class SpeechFinal extends SpeechEvent {
  /// Creates the event.
  const SpeechFinal(this.text);

  /// The recognised sentence.
  final String text;
}

/// The user stopped talking (the final text follows).
final class SpeechEnded extends SpeechEvent {
  /// Creates the event.
  const SpeechEnded();
}

/// Recognition failed. [code] is e.g. `no_match`, `network`, `busy`.
final class SpeechError extends SpeechEvent {
  /// Creates the event.
  const SpeechError(this.code);

  /// Error name from SpeechChannel.kt.
  final String code;
}

/// Speech-to-text. An interface so tests can use a fake.
abstract interface class SpeechService {
  /// Everything that happens while listening.
  Stream<SpeechEvent> get events;

  /// True when this phone has a speech recognition service.
  Future<bool> isAvailable();

  /// True once microphone permission is granted (asks the user if needed).
  Future<bool> ensurePermission();

  /// Starts listening in the language [localeTag] (e.g. `en-IN`).
  Future<void> start({required String localeTag});

  /// Stops listening and asks for the final result.
  Future<void> stop();

  /// Stops listening and throws the result away.
  Future<void> cancel();

  /// Opens Android's settings page for this app (to allow the microphone).
  Future<void> openAppSettings();
}

/// [SpeechService] backed by our Kotlin `SpeechChannel` (Android's
/// built-in SpeechRecognizer).
///
/// * **MethodChannel** = request → one reply (start, stop, permission…).
/// * **EventChannel** = a continuous Stream from Kotlin to Dart (partial
///   text, loudness, final text, errors).
class PlatformSpeechService implements SpeechService {
  /// Creates the service.
  PlatformSpeechService();

  /// Commands. Must match `SpeechChannel.METHODS` in Kotlin.
  static const MethodChannel methods = MethodChannel(
    'com.suwasghale.voiceledger/speech',
  );

  /// Event stream. Must match `SpeechChannel.EVENTS` in Kotlin.
  static const EventChannel eventChannel = EventChannel(
    'com.suwasghale.voiceledger/speech/events',
  );

  /// `receiveBroadcastStream()` asks Kotlin to start sending (onListen) when
  /// the first listener subscribes. Each raw event (a Map) becomes a
  /// typed [SpeechEvent].
  @override
  late final Stream<SpeechEvent> events = eventChannel
      .receiveBroadcastStream()
      .map(
        (Object? raw) =>
            SpeechEvent.fromMap(Map<Object?, Object?>.from(raw! as Map)),
      );

  @override
  Future<bool> isAvailable() async =>
      await methods.invokeMethod<bool>('isAvailable') ?? false;

  @override
  Future<bool> ensurePermission() async {
    if (await methods.invokeMethod<bool>('hasPermission') ?? false) return true;
    return await methods.invokeMethod<bool>('requestPermission') ?? false;
  }

  @override
  Future<void> start({required String localeTag}) =>
      methods.invokeMethod<void>('start', <String, Object?>{
        'locale': localeTag,
      });

  @override
  Future<void> stop() => methods.invokeMethod<void>('stop');

  @override
  Future<void> cancel() => methods.invokeMethod<void>('cancel');

  @override
  Future<void> openAppSettings() => methods.invokeMethod<void>('openAppSettings');
}
