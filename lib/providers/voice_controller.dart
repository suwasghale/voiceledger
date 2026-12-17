import 'dart:async';

import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:flutter/services.dart' show PlatformException;

import '../services/speech_service.dart';

/// Where the voice capture is in its life.
enum VoicePhase {
  /// Not listening.
  idle,

  /// Checking availability / permission, opening the microphone.
  starting,

  /// Microphone open, partial text arriving.
  listening,

  /// Final text received.
  done,

  /// Something went wrong ([VoiceController.errorMessage] says what).
  failed,
}

/// State of one voice capture (used by the capture sheet).
///
/// A small *state machine*: `idle → starting → listening → done`, or
/// `→ failed` at any point. The sheet just shows whatever [phase] is.
class VoiceController extends ChangeNotifier {
  /// Creates a controller for [localeTag] (e.g. `en-IN`).
  VoiceController(this._speech, {this.localeTag = 'en-IN'});

  final SpeechService _speech;

  /// Recognition language.
  final String localeTag;

  StreamSubscription<SpeechEvent>? _subscription;
  VoicePhase _phase = VoicePhase.idle;
  String _text = '';
  double _level = 0;
  String? _errorMessage;
  bool _permissionDenied = false;
  bool _disposed = false;

  /// Current phase.
  VoicePhase get phase => _phase;

  /// Recognised text so far (partial while listening, final when done).
  String get text => _text;

  /// Loudness from 0.0 (quiet) to 1.0 (loud), for the mic animation.
  double get level => _level;

  /// Friendly explanation when [phase] is [VoicePhase.failed].
  String? get errorMessage => _errorMessage;

  /// True when it failed because the microphone permission was refused.
  bool get permissionDenied => _permissionDenied;

  /// True while the microphone is open (or opening).
  bool get isActive =>
      _phase == VoicePhase.starting || _phase == VoicePhase.listening;

  /// Checks availability and permission, then starts listening.
  Future<void> start() async {
    _set(VoicePhase.starting, text: '', error: null);
    _permissionDenied = false;
    try {
      if (!await _speech.isAvailable()) {
        return _fail(
          'Speech recognition is not available on this phone. '
          'You can type instead.',
        );
      }
      if (!await _speech.ensurePermission()) {
        _permissionDenied = true;
        return _fail('VoiceLedger needs the microphone to hear you.');
      }
      // Listen to events BEFORE starting, so no event is missed.
      _subscription ??= _speech.events.listen(_onEvent);
      await _speech.start(localeTag: localeTag);
    } on PlatformException catch (e) {
      _fail('Could not start listening (${e.code}).');
    }
  }

  /// "I'm done talking" – ask for the final result now.
  Future<void> stop() => _speech.stop();

  /// Throws away the current capture.
  Future<void> cancel() async {
    await _speech.cancel();
    _set(VoicePhase.idle);
  }

  /// Opens Android settings so the user can allow the microphone.
  Future<void> openAppSettings() => _speech.openAppSettings();

  void _onEvent(SpeechEvent event) {
    // Exhaustive switch over the sealed class: if a new event type were
    // added, this would not compile until it is handled here.
    switch (event) {
      case SpeechReady():
        _set(VoicePhase.listening);
      case SpeechBegin():
        break;
      case SpeechLevel(:final double rms):
        // -2…10 dB → 0…1
        _level = ((rms + 2) / 12).clamp(0.0, 1.0);
        _notify();
      case SpeechPartial(:final String text):
        _set(VoicePhase.listening, text: text);
      case SpeechEnded():
        _level = 0;
        _notify();
      case SpeechFinal(:final String text):
        _level = 0;
        if (text.trim().isEmpty) {
          _fail("I didn't catch that. Tap the mic and try again.");
        } else {
          _set(VoicePhase.done, text: text);
        }
      case SpeechError(:final String code):
        _level = 0;
        _fail(messageFor(code));
    }
  }

  /// Friendly text for an error code from SpeechChannel.kt.
  static String messageFor(String code) => switch (code) {
    'no_match' => "I didn't catch that. Tap the mic and try again.",
    'speech_timeout' => "I didn't hear anything. Tap the mic and speak.",
    'network' =>
      'Speech needs an internet connection on this phone '
          '(or download offline speech in Google settings).',
    'busy' => 'The speech service is busy. Try again in a moment.',
    'permissions' => 'VoiceLedger needs the microphone to hear you.',
    'language' => 'This speech language is unavailable on this phone. Type instead or change Speech language in Settings.',
    'audio' => 'The microphone could not be used.',
    _ => 'Something went wrong ($code). Try again or type instead.',
  };

  void _fail(String message) =>
      _set(VoicePhase.failed, error: message);

  // Sentinel so `error: null` can clear the message.
  static const Object _keep = Object();

  void _set(VoicePhase phase, {String? text, Object? error = _keep}) {
    _phase = phase;
    if (text != null) _text = text;
    if (!identical(error, _keep)) _errorMessage = error as String?;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_subscription?.cancel());
    if (isActive) unawaited(_speech.cancel());
    super.dispose();
  }
}
