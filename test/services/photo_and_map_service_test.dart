import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:voiceledger/services/map_service.dart';
import 'package:voiceledger/services/photo_service.dart';

/// Receipt storage (real files in a temp folder) and the map channel
/// (Kotlin side replaced by a mock handler).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('PlatformPhotoService', () {
    late Directory temp;
    late PlatformPhotoService photos;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('voiceledger_test');
      photos = PlatformPhotoService(documents: () async => temp);
    });
    tearDown(() => temp.delete(recursive: true));

    test(
      'saveReceipt copies the picked file into documents/receipts',
      () async {
        // image_picker's file lives in a cache folder Android may clear.
        final File picked = File(p.join(temp.path, 'cache_photo.jpg'))
          ..writeAsBytesSync(<int>[1, 2, 3]);

        final String saved = await photos.saveReceipt(picked.path);

        expect(p.basename(p.dirname(saved)), 'receipts');
        expect(p.basename(saved), startsWith('receipt_'));
        expect(p.extension(saved), '.jpg');
        expect(File(saved).readAsBytesSync(), <int>[1, 2, 3]);
        // Deleting the cache file does not affect our copy.
        picked.deleteSync();
        expect(File(saved).existsSync(), isTrue);
      },
    );

    test('delete removes the file and ignores missing files', () async {
      final File f = File(p.join(temp.path, 'x.jpg'))
        ..writeAsBytesSync(<int>[0]);
      await photos.delete(f.path);
      expect(f.existsSync(), isFalse);
      await photos.delete(f.path); // no error the second time
    });
  });

  group('PlatformMapService', () {
    final TestDefaultBinaryMessenger messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(
      () =>
          messenger.setMockMethodCallHandler(PlatformMapService.channel, null),
    );

    test('hasMapsKey: true, and null counts as false', () async {
      Object? answer = true;
      messenger.setMockMethodCallHandler(
        PlatformMapService.channel,
        (MethodCall call) async => call.method == 'hasMapsKey' ? answer : null,
      );
      expect(await const PlatformMapService().hasGoogleMapsKey(), isTrue);
      answer = null;
      expect(await const PlatformMapService().hasGoogleMapsKey(), isFalse);
    });

    test('openMap sends lat, lng and label', () async {
      MethodCall? received;
      messenger.setMockMethodCallHandler(PlatformMapService.channel, (
        MethodCall call,
      ) async {
        received = call;
        return null;
      });
      await const PlatformMapService().openInMapsApp(
        lat: 27.7172,
        lng: 85.324,
        label: 'Rs 850 – lunch',
      );
      expect(received!.method, 'openMap');
      expect(received!.arguments, <String, Object?>{
        'lat': 27.7172,
        'lng': 85.324,
        'label': 'Rs 850 – lunch',
      });
    });

    test('NO_MAPS_APP becomes MapsAppMissingException', () async {
      messenger.setMockMethodCallHandler(
        PlatformMapService.channel,
        (MethodCall call) async => throw PlatformException(code: 'NO_MAPS_APP'),
      );
      await expectLater(
        const PlatformMapService().openInMapsApp(lat: 0, lng: 0, label: 'x'),
        throwsA(isA<MapsAppMissingException>()),
      );
    });
  });
}
