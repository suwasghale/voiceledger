import 'dart:async';

import '../services/location_service.dart';

/// Starts looking up the location *early* (when a sheet/form opens) so it
/// is usually ready by the time the user presses Save.
///
/// [result] waits at most [maxWait] more at save time, and never throws:
/// a missing location must never stop an expense from being saved.
class LocationCapture {
  /// Starts the lookup when [enabled]; otherwise does nothing.
  LocationCapture(LocationService location, {required bool enabled})
    : _future = enabled
          ? location.current().then<GeoPoint?>(
              (GeoPoint? p) => p,
              onError: (Object _) => null,
            )
          : Future<GeoPoint?>.value();

  final Future<GeoPoint?> _future;

  /// The position, or null when off, denied, unavailable or too slow.
  Future<GeoPoint?> result({
    Duration maxWait = const Duration(seconds: 3),
  }) => _future.timeout(maxWait, onTimeout: () => null);
}
