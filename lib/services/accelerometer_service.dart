import 'package:flutter/services.dart';
import 'package:meta/meta.dart';

/// One accelerometer reading: acceleration in m/s² (gravity included) and
/// the sensor time in milliseconds.
@immutable
class AccelSample {
  /// Creates a reading.
  const AccelSample(this.x, this.y, this.z, this.timeMs);

  /// Sideways.
  final double x;

  /// Up/down along the screen.
  final double y;

  /// Through the screen.
  final double z;

  /// Sensor time (ms), only used to measure gaps between readings.
  final int timeMs;
}

/// A stream of accelerometer readings. An interface so tests can fake it.
abstract interface class AccelerometerService {
  /// Readings while someone listens (the sensor is off otherwise).
  Stream<AccelSample> get samples;
}

/// [AccelerometerService] backed by `AccelerometerChannel.kt`.
class PlatformAccelerometerService implements AccelerometerService {
  /// Creates the service.
  PlatformAccelerometerService();

  /// Must match `AccelerometerChannel.NAME` in Kotlin.
  static const EventChannel channel = EventChannel(
    'com.suwasghale.voiceledger/accelerometer',
  );

  /// Each native event is a list `[x, y, z, timeMs]`.
  @override
  late final Stream<AccelSample> samples = channel
      .receiveBroadcastStream()
      .map((Object? raw) {
        final List<Object?> v = raw! as List<Object?>;
        return AccelSample(
          (v[0]! as num).toDouble(),
          (v[1]! as num).toDouble(),
          (v[2]! as num).toDouble(),
          (v[3]! as num).toInt(),
        );
      });
}
