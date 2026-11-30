import 'package:flutter/services.dart';

/// Shares text through Android's share sheet (WhatsApp, SMS, e-mail…).
///
/// An interface so tests can use a fake that just records what was
/// shared, instead of opening a real share sheet.
abstract interface class ShareService {
  /// Opens the share sheet with [text]. [subject] is used by e-mail apps.
  Future<void> shareText(String text, {String? subject});
}

/// [ShareService] implemented with our own **platform channel**.
///
/// A `MethodChannel` is a named pipe between Dart and native code:
/// 1. Dart calls `invokeMethod('shareText', {...})`;
/// 2. Flutter serialises the arguments and sends them to Android;
/// 3. `ShareChannel.kt` (registered in `MainActivity.kt`) receives the call
///    with the same channel name, starts an `ACTION_SEND` intent and
///    replies with `result.success(true)`;
/// 4. the Future here completes (or throws a [PlatformException]).
class PlatformShareService implements ShareService {
  /// Creates the service.
  const PlatformShareService();

  /// Must match `ShareChannel.NAME` in Kotlin exactly.
  static const MethodChannel channel = MethodChannel(
    'com.suwasghale.voiceledger/share',
  );

  @override
  Future<void> shareText(String text, {String? subject}) async {
    await channel.invokeMethod<bool>('shareText', <String, Object?>{
      'text': text,
      'subject': subject,
      'title': 'Share with',
    });
  }
}
