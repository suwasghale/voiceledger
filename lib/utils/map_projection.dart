import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

/// Turns latitude/longitude into x/y pixels for VoiceLedger's own map (used
/// when there is no Google Maps key).
///
/// It uses the simple *equirectangular* projection: x follows longitude,
/// y follows latitude (flipped, because screen y grows downwards). One
/// degree of longitude gets shorter towards the poles, so x is multiplied
/// by cos(latitude) – otherwise Kathmandu streets would look stretched.
/// Over a city this is accurate enough.
class MapProjection {
  /// Fits all [points] into the drawing area with [padding] (0.0–0.4).
  MapProjection(List<({double lat, double lng})> points, {this.padding = 0.12})
    : assert(points.isNotEmpty, 'need at least one point') {
    double minLat = points.first.lat, maxLat = points.first.lat;
    double minLng = points.first.lng, maxLng = points.first.lng;
    for (final ({double lat, double lng}) pt in points) {
      minLat = math.min(minLat, pt.lat);
      maxLat = math.max(maxLat, pt.lat);
      minLng = math.min(minLng, pt.lng);
      maxLng = math.max(maxLng, pt.lng);
    }
    // At least ~1 km across, so a single point is not zoomed in forever.
    const double minSpan = 0.01;
    _centerLat = (minLat + maxLat) / 2;
    _centerLng = (minLng + maxLng) / 2;
    _cosLat = math.cos(_centerLat * math.pi / 180);
    _spanY = math.max(maxLat - minLat, minSpan);
    _spanX = math.max((maxLng - minLng) * _cosLat, minSpan);
  }

  /// Empty border as a fraction of the area.
  final double padding;

  late final double _centerLat;
  late final double _centerLng;
  late final double _cosLat;
  late final double _spanX;
  late final double _spanY;

  /// Pixels per (corrected) degree for an area of [size]; the same scale is
  /// used for x and y so shapes keep their proportions.
  double _scale(Size size) => math.min(
    size.width * (1 - 2 * padding) / _spanX,
    size.height * (1 - 2 * padding) / _spanY,
  );

  /// Where ([lat], [lng]) is drawn in an area of [size].
  Offset project(double lat, double lng, Size size) {
    final double s = _scale(size);
    return Offset(
      size.width / 2 + (lng - _centerLng) * _cosLat * s,
      size.height / 2 - (lat - _centerLat) * s,
    );
  }

  /// Roughly how many metres one pixel is (for the scale bar).
  double metresPerPixel(Size size) => 111320 / _scale(size);
}
