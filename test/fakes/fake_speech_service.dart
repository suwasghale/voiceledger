import 'dart:async';

import 'package:voiceledger/services/speech_service.dart';

/// A [SpeechService] driven by the test: call [emit] to pretend Android
/// sent an event (ready, partial text, final text, error…).
class FakeSpeechService implements SpeechService {
  /// Creates the fake.
  FakeSpeechService({this.available = true, this.permission = true});

  /// What [isAvailable] answers.
  bool available;

  /// What [ensurePermission] answers.
  bool permission;

  /// Calls made, in order (e.g. `start:en-IN`, `stop`, `cancel`).
  final List<String> calls = <String>[];

  final StreamController<SpeechEvent> _events =
      StreamController<SpeechEvent>.broadcast();

  /// Pretend the native side sent [event].
  void emit(SpeechEvent event) => _events.add(event);

  @override
  Stream<SpeechEvent> get events => _events.stream;

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> ensurePermission() async => permission;

  @override
  Future<void> start({required String localeTag}) async =>
      calls.add('start:$localeTag');

  @override
  Future<void> stop() async => calls.add('stop');

  @override
  Future<void> cancel() async => calls.add('cancel');

  @override
  Future<void> openAppSettings() async => calls.add('openAppSettings');
}
