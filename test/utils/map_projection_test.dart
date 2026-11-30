import 'dart:ui' show Color, Offset, Size;

import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/utils/map_projection.dart';
import 'package:voiceledger/widgets/offline_map.dart';

/// The maths behind the offline map: lat/lng → pixels, tap hit-testing,
/// the grid and the scale-bar label.
void main() {
  const Size size = Size(400, 400);
  // Kathmandu (Thamel) and Patan: about 4.9 km apart.
  const ({double lat, double lng}) thamel = (lat: 27.7149, lng: 85.3123);
  const ({double lat, double lng}) patan = (lat: 27.6727, lng: 85.3250);
  const ({double lat, double lng}) west = (lat: 27.7000, lng: 85.3000);

  group('MapProjection', () {
    test('a single point is drawn in the middle', () {
      final MapProjection p = MapProjection(<({double lat, double lng})>[
        thamel,
      ]);
      expect(p.project(thamel.lat, thamel.lng, size), const Offset(200, 200));
    });

    test('north is up and east is right', () {
      final MapProjection p = MapProjection(<({double lat, double lng})>[
        thamel,
        patan,
      ]);
      final Offset t = p.project(thamel.lat, thamel.lng, size);
      final Offset s = p.project(patan.lat, patan.lng, size);
      expect(t.dy, lessThan(s.dy)); // Thamel is further north → higher
      expect(t.dx, lessThan(s.dx)); // Patan is further east → right
    });

    test('every point stays inside the padded area', () {
      final List<({double lat, double lng})> points =
          <({double lat, double lng})>[thamel, patan, west];
      final MapProjection p = MapProjection(points, padding: 0.1);
      for (final ({double lat, double lng}) pt in points) {
        final Offset o = p.project(pt.lat, pt.lng, size);
        expect(o.dx, inInclusiveRange(40 - 1e-9, 360 + 1e-9));
        expect(o.dy, inInclusiveRange(40 - 1e-9, 360 + 1e-9));
      }
    });

    test('metres per pixel matches the real distance', () {
      final MapProjection p = MapProjection(<({double lat, double lng})>[
        thamel,
        patan,
      ]);
      final double pixels =
          (p.project(thamel.lat, thamel.lng, size) -
                  p.project(patan.lat, patan.lng, size))
              .distance;
      final double km = pixels * p.metresPerPixel(size) / 1000;
      expect(km, closeTo(4.9, 0.3)); // ≈ 4.9 km in a straight line
    });
  });

  group('OfflineMap', () {
    const Color black = Color(0xFF000000);
    final List<MapDot> dots = <MapDot>[
      (id: 1, lat: thamel.lat, lng: thamel.lng, weight: 1, color: black),
      (id: 2, lat: patan.lat, lng: patan.lng, weight: 1, color: black),
    ];
    final MapProjection p = MapProjection(<({double lat, double lng})>[
      thamel,
      patan,
    ]);

    test('a tap near a dot selects it; a tap on empty space does not', () {
      final Offset t = p.project(thamel.lat, thamel.lng, size);
      expect(OfflineMap.hitTest(dots, p, size, t + const Offset(10, 10)), 1);
      final Offset s = p.project(patan.lat, patan.lng, size);
      expect(OfflineMap.hitTest(dots, p, size, s), 2);
      expect(OfflineMap.hitTest(dots, p, size, const Offset(5, 395)), isNull);
    });

    test('grid spacing is a nice number at least 60 px wide', () {
      expect(OfflineMapPainter.gridMetres(1), 100); // 50 m = 50 px: too small
      expect(OfflineMapPainter.gridMetres(10), 1000);
      expect(OfflineMapPainter.gridMetres(30), 2000);
    });

    test('scale-bar label', () {
      expect(OfflineMapPainter.label(500), '500 m');
      expect(OfflineMapPainter.label(2000), '2 km');
    });
  });
}
