import 'package:flutter/services.dart';

/// A position on Earth; [accuracy] is in metres.
typedef GeoPoint = ({double lat, double lng, double accuracy});

/// "Where am I?" An interface so tests can fake it.
abstract interface class LocationService {
  /// True once location permission is granted.
  Future<bool> hasPermission();

  /// Shows the system dialog; true when the user allowed (fine or coarse).
  Future<bool> requestPermission();

  /// The current position, or null (no permission, location off, timeout).
  Future<GeoPoint?> current({Duration timeout});
}

/// [LocationService] backed by `LocationChannel.kt`.
class PlatformLocationService implements LocationService {
  /// Creates the service.
  const PlatformLocationService();

  /// Must match `LocationChannel.NAME` in Kotlin.
  static const MethodChannel channel = MethodChannel(
    'com.suwasghale.voiceledger/location',
  );

  @override
  Future<bool> hasPermission() async =>
      await channel.invokeMethod<bool>('hasPermission') ?? false;

  @override
  Future<bool> requestPermission() async =>
      await channel.invokeMethod<bool>('requestPermission') ?? false;

  @override
  Future<GeoPoint?> current({
    Duration timeout = const Duration(seconds: 8),
  }) async {
    final Map<Object?, Object?>? m = await channel
        .invokeMapMethod<Object?, Object?>('getCurrent', <String, Object?>{
          'timeoutMs': timeout.inMilliseconds,
        });
    if (m == null) return null;
    return (
      lat: (m['lat']! as num).toDouble(),
      lng: (m['lng']! as num).toDouble(),
      accuracy: (m['accuracy'] as num?)?.toDouble() ?? 0,
    );
  }
}
