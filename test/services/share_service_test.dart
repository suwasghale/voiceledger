import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/services/share_service.dart';

/// Tests the Dart side of the platform channel. The Kotlin side is replaced
/// by a mock handler that records the call – exactly what Android receives.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final TestDefaultBinaryMessenger messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(
    () => messenger.setMockMethodCallHandler(
      PlatformShareService.channel,
      null,
    ),
  );

  test('sends method "shareText" with the text and subject', () async {
    MethodCall? received;
    messenger.setMockMethodCallHandler(PlatformShareService.channel, (
      MethodCall call,
    ) async {
      received = call;
      return true;
    });

    await const PlatformShareService().shareText('Rs 850 · Lunch', subject: 'x');

    expect(received!.method, 'shareText');
    expect(received!.arguments, <String, Object?>{
      'text': 'Rs 850 · Lunch',
      'subject': 'x',
      'title': 'Share with',
    });
  });

  test('a native error arrives in Dart as a PlatformException', () async {
    messenger.setMockMethodCallHandler(
      PlatformShareService.channel,
      (MethodCall call) async =>
          throw PlatformException(code: 'NO_APP', message: 'No app'),
    );
    await expectLater(
      const PlatformShareService().shareText('hi'),
      throwsA(isA<PlatformException>()),
    );
  });
}
