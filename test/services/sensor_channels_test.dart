import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/services/accelerometer_service.dart';
import 'package:voiceledger/services/launch_actions.dart';
import 'package:voiceledger/services/location_service.dart';
import 'package:voiceledger/services/reminder_service.dart';
import 'package:voiceledger/utils/location_capture.dart';

import '../fakes/fake_services.dart';

/// The Dart side of the Phase 9 channels, with the Kotlin side mocked.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final TestDefaultBinaryMessenger messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  test('accelerometer: native [x, y, z, t] lists become AccelSamples',
      () async {
    messenger.setMockStreamHandler(
      PlatformAccelerometerService.channel,
      MockStreamHandler.inline(
        onListen: (Object? _, MockStreamHandlerEventSink sink) {
          sink
            ..success(<Object>[0.1, 9.8, 0.2, 1000])
            ..success(<Object>[25, 3, 1, 1020])
            ..endOfStream();
        },
      ),
    );
    final List<AccelSample> s = await PlatformAccelerometerService().samples
        .toList();
    expect(s, hasLength(2));
    expect(s[0].y, 9.8);
    expect(s[1].x, 25.0);
    expect(s[1].timeMs, 1020);
    messenger.setMockStreamHandler(PlatformAccelerometerService.channel, null);
  });

  group('location', () {
    tearDown(
      () => messenger.setMockMethodCallHandler(
        PlatformLocationService.channel,
        null,
      ),
    );

    test('getCurrent maps {lat, lng, accuracy}; timeout is sent', () async {
      MethodCall? received;
      messenger.setMockMethodCallHandler(PlatformLocationService.channel, (
        MethodCall call,
      ) async {
        received = call;
        return switch (call.method) {
          'getCurrent' => <String, Object>{
            'lat': 27.7172,
            'lng': 85.324,
            'accuracy': 12.5,
          },
          _ => true,
        };
      });
      const PlatformLocationService location = PlatformLocationService();
      final GeoPoint? p = await location.current(
        timeout: const Duration(seconds: 5),
      );
      expect(p, (lat: 27.7172, lng: 85.324, accuracy: 12.5));
      expect(received!.arguments, <String, Object?>{'timeoutMs': 5000});
      expect(await location.hasPermission(), isTrue);
      expect(await location.requestPermission(), isTrue);
    });

    test('no permission / location off → null', () async {
      messenger.setMockMethodCallHandler(
        PlatformLocationService.channel,
        (MethodCall call) async => null,
      );
      expect(await const PlatformLocationService().current(), isNull);
    });
  });

  test('reminder: schedule sends hour and minute; other calls go through',
      () async {
    final List<MethodCall> calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(PlatformReminderService.channel, (
      MethodCall call,
    ) async {
      calls.add(call);
      return call.method == 'requestPermission' ? true : null;
    });
    const PlatformReminderService r = PlatformReminderService();
    expect(await r.requestPermission(), isTrue);
    await r.schedule(hour: 21, minute: 30);
    await r.cancel();
    await r.showNow();
    expect(calls[1].arguments, <String, Object?>{'hour': 21, 'minute': 30});
    expect(
      calls.map((MethodCall c) => c.method),
      <String>['requestPermission', 'schedule', 'cancel', 'showNow'],
    );
    messenger.setMockMethodCallHandler(PlatformReminderService.channel, null);
  });

  group('launch actions (Kotlin → Dart calls)', () {
    test('initial action is asked once from Kotlin', () async {
      messenger.setMockMethodCallHandler(
        PlatformLaunchActions.channel,
        (MethodCall call) async => 'voice',
      );
      expect(await PlatformLaunchActions().initialAction(), 'voice');
      messenger.setMockMethodCallHandler(PlatformLaunchActions.channel, null);
    });

    test('Kotlin calling "onAction" arrives on the actions stream', () async {
      final PlatformLaunchActions launch = PlatformLaunchActions();
      final Future<String> first = launch.actions.first;
      // Simulate Kotlin's channel.invokeMethod("onAction", "voice").
      await messenger.handlePlatformMessage(
        PlatformLaunchActions.channel.name,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('onAction', 'voice'),
        ),
        (ByteData? _) {},
      );
      expect(await first, 'voice');
    });
  });

  group('LocationCapture', () {
    test('off → null without asking', () async {
      final FakeLocationService loc = FakeLocationService(
        position: (lat: 1, lng: 2, accuracy: 3),
      );
      expect(await LocationCapture(loc, enabled: false).result(), isNull);
    });

    test('on → the position', () async {
      final FakeLocationService loc = FakeLocationService(
        position: (lat: 1, lng: 2, accuracy: 3),
      );
      expect(
        await LocationCapture(loc, enabled: true).result(),
        (lat: 1.0, lng: 2.0, accuracy: 3.0),
      );
    });

    test('a slow or failing GPS never blocks saving', () async {
      expect(
        await LocationCapture(_SlowLocation(), enabled: true).result(
          maxWait: const Duration(milliseconds: 20),
        ),
        isNull,
      );
      expect(
        await LocationCapture(_FailingLocation(), enabled: true).result(),
        isNull,
      );
    });
  });
}

class _SlowLocation extends FakeLocationService {
  @override
  Future<GeoPoint?> current({Duration timeout = Duration.zero}) =>
      Completer<GeoPoint?>().future; // never answers
}

class _FailingLocation extends FakeLocationService {
  @override
  Future<GeoPoint?> current({Duration timeout = Duration.zero}) =>
      Future<GeoPoint?>.error(PlatformException(code: 'X'));
}
