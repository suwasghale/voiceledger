import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// An animated ring that fills up as you spend, with text in the middle.
///
/// Two animation styles are used on purpose:
/// * **explicit** – an [AnimationController] drives the arc. We start it
///   ourselves (`forward()`) and choose duration and curve, and the ring
///   grows smoothly from its old value to the new one;
/// * **implicit** – the [AnimatedSwitcher] in the middle cross-fades the
///   text on its own whenever the text changes.
class SafeToSpendRing extends StatefulWidget {
  /// Creates the ring.
  const SafeToSpendRing({
    required this.progress,
    required this.color,
    required this.centerTitle,
    required this.centerValue,
    required this.centerSubtitle,
    this.size = 200,
    this.strokeWidth = 18,
    this.onTap,
    super.key,
  });

  /// How full the ring is, 0.0 (empty) to 1.0 (full).
  final double progress;

  /// Colour of the filled part (green / amber / red).
  final Color color;

  /// Small text above the number, e.g. "Safe to spend today".
  final String centerTitle;

  /// The big number, e.g. "Rs 700".
  final String centerValue;

  /// Small text below the number, e.g. "of Rs 1,000".
  final String centerSubtitle;

  /// Width and height of the ring.
  final double size;

  /// Thickness of the ring.
  final double strokeWidth;

  /// Called when the ring is tapped (switches today / month view).
  final VoidCallback? onTap;

  @override
  State<SafeToSpendRing> createState() => _SafeToSpendRingState();
}

/// `SingleTickerProviderStateMixin` gives the controller a "ticker": a
/// callback once per screen frame (60×/s), only while the widget is visible.
class _SafeToSpendRingState extends State<SafeToSpendRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _progress;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _animateFrom(0); // first appearance: sweep in from empty
  }

  /// Called when the parent rebuilds us with new values.
  @override
  void didUpdateWidget(SafeToSpendRing old) {
    super.didUpdateWidget(old);
    if (old.progress != widget.progress) {
      _animateFrom(_progress.value); // continue from where the arc is now
    }
  }

  void _animateFrom(double start) {
    // A Tween maps the controller's 0→1 to start→target; the curve makes
    // it fast at first and gentle at the end.
    _progress = Tween<double>(begin: start, end: widget.progress).animate(
      CurvedAnimation(parent: _controller, curve: Curves.easeOutCubic),
    );
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose(); // always free controllers
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final TextTheme text = Theme.of(context).textTheme;

    return Semantics(
      button: widget.onTap != null,
      label:
          '${widget.centerTitle}: ${widget.centerValue}, '
          '${widget.centerSubtitle}',
      excludeSemantics: true,
      child: GestureDetector(
        onTap: widget.onTap,
        child: SizedBox.square(
          dimension: widget.size,
          // AnimatedBuilder rebuilds only the painter on every frame.
          child: AnimatedBuilder(
            animation: _progress,
            builder: (BuildContext context, Widget? child) => CustomPaint(
              painter: SafeToSpendRingPainter(
                progress: _progress.value,
                color: widget.color,
                // A faint tint of the brand colour: visible on any card
                // background, in light and dark mode.
                trackColor: colors.primary.withValues(alpha: 0.14),
                strokeWidth: widget.strokeWidth,
              ),
              child: child,
            ),
            // The text does not change every frame, so it is built once
            // and passed in as `child` (a common performance trick).
            child: Padding(
              padding: EdgeInsets.all(widget.strokeWidth + 8),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 300),
                  child: Column(
                    key: ValueKey<String>(
                      widget.centerTitle + widget.centerValue,
                    ),
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        widget.centerTitle,
                        style: text.labelLarge?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                      Text(
                        widget.centerValue,
                        style: text.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: widget.color,
                        ),
                      ),
                      Text(
                        widget.centerSubtitle,
                        style: text.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Draws the ring with the Canvas API (our *custom painter*).
///
/// [paint] runs whenever Flutter needs a new picture; [shouldRepaint]
/// tells it whether anything changed since last time.
class SafeToSpendRingPainter extends CustomPainter {
  /// Creates the painter.
  SafeToSpendRingPainter({
    required this.progress,
    required this.color,
    required this.trackColor,
    required this.strokeWidth,
  });

  /// 0.0–1.0 of the ring filled.
  final double progress;

  /// Colour of the filled arc.
  final Color color;

  /// Colour of the empty background ring.
  final Color trackColor;

  /// Ring thickness.
  final double strokeWidth;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset center = size.center(Offset.zero);
    final double radius = (math.min(size.width, size.height) - strokeWidth) / 2;
    final Rect rect = Rect.fromCircle(center: center, radius: radius);

    // 1. Background track: a full grey circle outline.
    final Paint track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..color = trackColor;
    canvas.drawCircle(center, radius, track);

    final double sweep = 2 * math.pi * progress.clamp(0.0, 1.0);
    if (sweep <= 0) return;

    // 2. The filled arc. Angles are in radians; −π/2 = 12 o'clock.
    //    A SweepGradient makes the colour get stronger along the arc.
    //    The round cap sticks out *before* the start angle; we rotate the
    //    gradient back by the cap's angle so the cap gets the light colour
    //    instead of wrapping round to the dark end colour.
    const double start = -math.pi / 2;
    final double capAngle = (strokeWidth / 2) / radius;
    final double gradientEnd = ((sweep + capAngle) / (2 * math.pi)).clamp(
      0.01,
      1.0,
    );
    final Paint arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round
      ..shader = SweepGradient(
        colors: <Color>[color.withValues(alpha: 0.55), color],
        stops: <double>[0, gradientEnd],
        transform: GradientRotation(start - capAngle),
      ).createShader(rect);
    canvas.drawArc(rect, start, sweep, false, arc);

    // 3. A small white dot at the end of the arc.
    final Offset end = Offset(
      center.dx + radius * math.cos(start + sweep),
      center.dy + radius * math.sin(start + sweep),
    );
    canvas.drawCircle(end, strokeWidth / 4, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(SafeToSpendRingPainter old) =>
      old.progress != progress ||
      old.color != color ||
      old.trackColor != trackColor ||
      old.strokeWidth != strokeWidth;
}
