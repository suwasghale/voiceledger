import 'package:flutter/services.dart';

/// Thrown by [MapService.openInMapsApp] when no app can show a map.
class MapsAppMissingException implements Exception {
  /// Creates the exception.
  const MapsAppMissingException();

  @override
  String toString() => 'MapsAppMissingException: no maps app installed';
}

/// Map helpers. An interface so tests can fake it.
abstract interface class MapService {
  /// True when a Google Maps API key was built into the app.
  Future<bool> hasGoogleMapsKey();

  /// Shows a place in the phone's maps app (works without any API key).
  /// Throws [MapsAppMissingException] if the phone has no maps app.
  Future<void> openInMapsApp({
    required double lat,
    required double lng,
    required String label,
  });
}

/// [MapService] backed by `AppChannel.kt`.
class PlatformMapService implements MapService {
  /// Creates the service.
  const PlatformMapService();

  /// Same channel as the launch actions (`AppChannel.NAME` in Kotlin).
  static const MethodChannel channel = MethodChannel(
    'com.suwasghale.voiceledger/app',
  );

  @override
  Future<bool> hasGoogleMapsKey() async =>
      await channel.invokeMethod<bool>('hasMapsKey') ?? false;

  @override
  Future<void> openInMapsApp({
    required double lat,
    required double lng,
    required String label,
  }) async {
    try {
      await channel.invokeMethod<void>('openMap', <String, Object?>{
        'lat': lat,
        'lng': lng,
        'label': label,
      });
    } on PlatformException catch (e) {
      // Kotlin answers NO_MAPS_APP when no app handles `geo:` links.
      if (e.code == 'NO_MAPS_APP') throw const MapsAppMissingException();
      rethrow;
    }
  }
}
