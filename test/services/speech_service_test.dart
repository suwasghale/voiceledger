import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/services/speech_service.dart';

/// The Dart half of the speech platform channels. The Kotlin half is
/// replaced by mock handlers that behave like SpeechChannel.kt.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final TestDefaultBinaryMessenger messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger
      ..setMockMethodCallHandler(PlatformSpeechService.methods, null)
      ..setMockStreamHandler(PlatformSpeechService.eventChannel, null);
  });

  group('SpeechEvent.fromMap (sealed class)', () {
    test('every type the Kotlin code sends', () {
      expect(SpeechEvent.fromMap(<String, Object?>{'type': 'ready'}),
          isA<SpeechReady>());
      expect(SpeechEvent.fromMap(<String, Object?>{'type': 'begin'}),
          isA<SpeechBegin>());
      expect(
        (SpeechEvent.fromMap(<String, Object?>{'type': 'level', 'rms': 4})
                as SpeechLevel)
            .rms,
        4.0,
      );
      expect(
        (SpeechEvent.fromMap(<String, Object?>{
          'type': 'partial',
          'text': 'paid 850',
        }) as SpeechPartial)
            .text,
        'paid 850',
      );
      expect(
        (SpeechEvent.fromMap(<String, Object?>{
          'type': 'final',
          'text': 'paid 850 for lunch',
        }) as SpeechFinal)
            .text,
        'paid 850 for lunch',
      );
      expect(SpeechEvent.fromMap(<String, Object?>{'type': 'speechEnd'}),
          isA<SpeechEnded>());
      expect(
        (SpeechEvent.fromMap(<String, Object?>{
          'type': 'error',
          'code': 'no_match',
        }) as SpeechError)
            .code,
        'no_match',
      );
    });

    test('unknown types become an error instead of a crash', () {
      final SpeechEvent e = SpeechEvent.fromMap(<String, Object?>{'type': 'x'});
      expect((e as SpeechError).code, 'unexpected_event_x');
    });
  });

  test('ensurePermission asks only when not granted yet', () async {
    final List<String> calls = <String>[];
    messenger.setMockMethodCallHandler(PlatformSpeechService.methods, (
      MethodCall call,
    ) async {
      calls.add(call.method);
      return switch (call.method) {
        'hasPermission' => false,
        'requestPermission' => true,
        _ => null,
      };
    });
    expect(await PlatformSpeechService().ensurePermission(), isTrue);
    expect(calls, <String>['hasPermission', 'requestPermission']);
  });

  test('start sends the locale; stop/cancel/openAppSettings are sent', () async {
    final List<MethodCall> calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(PlatformSpeechService.methods, (
      MethodCall call,
    ) async {
      calls.add(call);
      return call.method == 'isAvailable' ? true : null;
    });
    final PlatformSpeechService speech = PlatformSpeechService();
    expect(await speech.isAvailable(), isTrue);
    await speech.start(localeTag: 'en-GB');
    await speech.stop();
    await speech.cancel();
    await speech.openAppSettings();
    expect(calls[1].arguments, <String, Object?>{'locale': 'en-GB'});
    expect(calls.map((MethodCall c) => c.method), <String>[
      'isAvailable',
      'start',
      'stop',
      'cancel',
      'openAppSettings',
    ]);
  });

  test('the EventChannel stream turns native maps into typed events',
      () async {
    messenger.setMockStreamHandler(
      PlatformSpeechService.eventChannel,
      MockStreamHandler.inline(
        onListen: (Object? args, MockStreamHandlerEventSink sink) {
          sink
            ..success(<String, Object?>{'type': 'ready'})
            ..success(<String, Object?>{'type': 'partial', 'text': 'paid'})
            ..success(<String, Object?>{'type': 'final', 'text': 'paid 850'})
            ..endOfStream();
        },
      ),
    );
    final List<SpeechEvent> events = await PlatformSpeechService().events
        .toList();
    expect(events.map((SpeechEvent e) => e.runtimeType), <Type>[
      SpeechReady,
      SpeechPartial,
      SpeechFinal,
    ]);
  });
}
