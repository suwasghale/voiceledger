import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/providers/voice_controller.dart';
import 'package:voiceledger/services/speech_service.dart';

import '../fakes/fake_speech_service.dart';

/// The voice state machine: idle → starting → listening → done / failed.
void main() {
  late FakeSpeechService speech;
  late VoiceController voice;

  setUp(() {
    speech = FakeSpeechService();
    voice = VoiceController(speech, localeTag: 'en-GB');
  });
  tearDown(() => voice.dispose());

  /// Lets queued stream events reach the controller.
  Future<void> flush() => Future<void>.delayed(Duration.zero);

  test('happy path: ready → partial text → final text', () async {
    await voice.start();
    expect(speech.calls, <String>['start:en-GB']);
    expect(voice.phase, VoicePhase.starting);

    speech.emit(const SpeechReady());
    await flush();
    expect(voice.phase, VoicePhase.listening);
    expect(voice.isActive, isTrue);

    speech.emit(const SpeechPartial('paid 850'));
    await flush();
    expect(voice.text, 'paid 850');

    speech.emit(const SpeechLevel(4)); // (4 + 2) / 12 = 0.5
    await flush();
    expect(voice.level, closeTo(0.5, 1e-9));

    speech
      ..emit(const SpeechEnded())
      ..emit(const SpeechFinal('paid 850 for lunch'));
    await flush();
    expect(voice.phase, VoicePhase.done);
    expect(voice.text, 'paid 850 for lunch');
    expect(voice.level, 0);
  });

  test('no speech service on the phone', () async {
    speech.available = false;
    await voice.start();
    expect(voice.phase, VoicePhase.failed);
    expect(voice.errorMessage, contains('not available'));
    expect(speech.calls, isEmpty);
  });

  test('microphone permission refused', () async {
    speech.permission = false;
    await voice.start();
    expect(voice.phase, VoicePhase.failed);
    expect(voice.permissionDenied, isTrue);
    await voice.openAppSettings();
    expect(speech.calls, <String>['openAppSettings']);
  });

  test('errors from Android become friendly messages', () async {
    await voice.start();
    speech.emit(const SpeechError('network'));
    await flush();
    expect(voice.phase, VoicePhase.failed);
    expect(voice.errorMessage, contains('internet'));

    expect(VoiceController.messageFor('no_match'), contains("didn't catch"));
    expect(VoiceController.messageFor('busy'), contains('busy'));
    expect(VoiceController.messageFor('weird'), contains('weird'));
  });

  test('an empty final result counts as "did not catch that"', () async {
    await voice.start();
    speech.emit(const SpeechFinal('   '));
    await flush();
    expect(voice.phase, VoicePhase.failed);
  });

  test('a PlatformException while starting fails gracefully', () async {
    final VoiceController broken = VoiceController(_ThrowingSpeech());
    await broken.start();
    expect(broken.phase, VoicePhase.failed);
    expect(broken.errorMessage, contains('BUSY'));
    broken.dispose();
  });

  test('stop asks for the final result; cancel goes back to idle', () async {
    await voice.start();
    await voice.stop();
    await voice.cancel();
    expect(speech.calls, <String>['start:en-GB', 'stop', 'cancel']);
    expect(voice.phase, VoicePhase.idle);
  });
}

class _ThrowingSpeech extends FakeSpeechService {
  @override
  Future<void> start({required String localeTag}) =>
      Future<void>.error(PlatformException(code: 'BUSY'));
}
