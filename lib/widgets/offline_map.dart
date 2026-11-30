import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../utils/map_projection.dart';

/// One place drawn on the [OfflineMap].
typedef MapDot = ({int id, double lat, double lng, double weight, Color color});

/// VoiceLedger's own map, used when there is no Google Maps key.
///
/// No street tiles (those need a map provider and a key): it draws a
/// metre grid and a scale bar, then one dot per expense, placed with
/// [MapProjection]. Bigger dots = bigger amounts. Tap a dot to select it.
class OfflineMap extends StatelessWidget {
  /// Creates the map.
  const OfflineMap({
    required this.dots,
    required this.onSelect,
    this.selectedId,
    super.key,
  });

  /// The places to draw (at least one).
  final List<MapDot> dots;

  /// Selected dot's id, drawn with a ring.
  final int? selectedId;

  /// Called with the tapped dot's id.
  final ValueChanged<int> onSelect;

  /// How close (in pixels) a tap must be to count as hitting a dot.
  static const double tapRadius = 28;

  /// The dot nearest to [tap] within [tapRadius], or null.
  /// Static and public so it can be unit-tested.
  static int? hitTest(
    List<MapDot> dots,
    MapProjection projection,
    Size size,
    Offset tap,
  ) {
    int? best;
    double bestDistance = tapRadius;
    for (final MapDot d in dots) {
      final double distance =
          (projection.project(d.lat, d.lng, size) - tap).distance;
      if (distance <= bestDistance) {
        bestDistance = distance;
        best = d.id;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final MapProjection projection = MapProjection(<({double lat, double lng})>[
      for (final MapDot d in dots) (lat: d.lat, lng: d.lng),
    ]);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size size = constraints.biggest;
        return Semantics(
          label:
              'Spending map with ${dots.length} '
              '${dots.length == 1 ? 'place' : 'places'}',
          child: GestureDetector(
            // onTapUp gives the position of the finger in this widget.
            onTapUp: (TapUpDetails details) {
              final int? id = hitTest(
                dots,
                projection,
                size,
                details.localPosition,
              );
              if (id != null) onSelect(id);
            },
            child: ClipRect(
              child: CustomPaint(
                size: size,
                painter: OfflineMapPainter(
                  dots: dots,
                  projection: projection,
                  selectedId: selectedId,
                  background: colors.surfaceContainerLow,
                  gridColor: colors.outlineVariant,
                  textColor: colors.onSurfaceVariant,
                  ringColor: colors.onSurface,
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Draws the grid, scale bar and dots of the [OfflineMap].
class OfflineMapPainter extends CustomPainter {
  /// Creates the painter.
  OfflineMapPainter({
    required this.dots,
    required this.projection,
    required this.selectedId,
    required this.background,
    required this.gridColor,
    required this.textColor,
    required this.ringColor,
  });

  /// Places to draw.
  final List<MapDot> dots;

  /// lat/lng → pixels.
  final MapProjection projection;

  /// Which dot gets a ring.
  final int? selectedId;

  /// Colours from the theme (so dark mode works).
  final Color background, gridColor, textColor, ringColor;

  /// Grid spacing in metres: the smallest "nice" value that is at least
  /// 60 px on screen.
  static double gridMetres(double metresPerPixel) {
    const List<double> nice = <double>[
      50,
      100,
      250,
      500,
      1000,
      2000,
      5000,
      10000,
      25000,
      50000,
      100000,
      250000,
      500000,
      1000000,
    ];
    for (final double m in nice) {
      if (m / metresPerPixel >= 60) return m;
    }
    return nice.last;
  }

  /// "500 m" / "2 km".
  static String label(double metres) =>
      metres >= 1000 ? '${(metres / 1000).round()} km' : '${metres.round()} m';

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = background);

    // Grid: lines every `step` pixels, starting from the centre.
    final double mpp = projection.metresPerPixel(size);
    final double metres = gridMetres(mpp);
    final double step = metres / mpp;
    final Paint grid = Paint()
      ..color = gridColor
      ..strokeWidth = 1;
    final Offset c = size.center(Offset.zero);
    for (double x = c.dx % step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }
    for (double y = c.dy % step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    // Dots: area grows with the amount (radius ∝ √weight), biggest first
    // so small ones stay visible on top.
    final double maxWeight = dots.map((MapDot d) => d.weight).fold(1, math.max);
    final List<MapDot> ordered = List<MapDot>.of(dots)
      ..sort((MapDot a, MapDot b) => b.weight.compareTo(a.weight));
    for (final MapDot d in ordered) {
      final Offset p = projection.project(d.lat, d.lng, size);
      final double r = 7 + 11 * math.sqrt(d.weight / maxWeight);
      canvas.drawCircle(p, r, Paint()..color = d.color.withValues(alpha: 0.85));
      canvas.drawCircle(
        p,
        r,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
      if (d.id == selectedId) {
        canvas.drawCircle(
          p,
          r + 5,
          Paint()
            ..color = ringColor
            ..style = PaintingStyle.stroke
            ..strokeWidth = 3,
        );
      }
    }

    // Scale bar, bottom-left: one grid square long.
    final Paint bar = Paint()
      ..color = textColor
      ..strokeWidth = 2;
    final Offset start = Offset(16, size.height - 16);
    final Offset end = start + Offset(step, 0);
    canvas
      ..drawLine(start, end, bar)
      ..drawLine(start, start - const Offset(0, 6), bar)
      ..drawLine(end, end - const Offset(0, 6), bar);
    final TextPainter text = TextPainter(
      text: TextSpan(
        text: label(metres),
        style: TextStyle(color: textColor, fontSize: 12),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    text.paint(canvas, start + Offset(0, -8 - text.height));
    text.dispose();
  }

  @override
  bool shouldRepaint(OfflineMapPainter old) =>
      old.dots != dots ||
      old.selectedId != selectedId ||
      old.background != background;
}
