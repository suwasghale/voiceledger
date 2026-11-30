import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

/// The big round microphone button of the voice capture sheet.
///
/// While [listening] it pulses: an [AnimationController] repeats forever
/// and a [CustomPainter] draws three rings spreading out and fading, like
/// ripples in water. The rings also grow with [level] (how loud you are),
/// so the user can *see* that the phone hears them.
class MicButton extends StatefulWidget {
  /// Creates the button.
  const MicButton({
    required this.listening,
    required this.onPressed,
    this.level = 0,
    this.size = 120,
    super.key,
  });

  /// True while the microphone is open.
  final bool listening;

  /// Loudness, 0.0–1.0.
  final double level;

  /// Tap: start listening, or stop when already listening.
  final VoidCallback? onPressed;

  /// Diameter of the button itself (the ripples go beyond it).
  final double size;

  @override
  State<MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<MicButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  );

  @override
  void initState() {
    super.initState();
    if (widget.listening) _pulse.repeat();
  }

  @override
  void didUpdateWidget(MicButton old) {
    super.didUpdateWidget(old);
    if (widget.listening && !_pulse.isAnimating) {
      _pulse.repeat(); // start pulsing
    } else if (!widget.listening && _pulse.isAnimating) {
      _pulse
        ..stop()
        ..value = 0; // calm down
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme colors = Theme.of(context).colorScheme;
    final double outer = widget.size * 1.9;

    return Semantics(
      button: true,
      label: widget.listening ? 'Stop listening' : 'Start listening',
      child: SizedBox.square(
        dimension: outer,
        child: Stack(
          alignment: Alignment.center,
          children: <Widget>[
            // 1. Ripples (repaint every frame while pulsing).
            AnimatedBuilder(
              animation: _pulse,
              builder: (BuildContext context, Widget? _) => CustomPaint(
                size: Size.square(outer),
                painter: RipplePainter(
                  progress: _pulse.value,
                  level: widget.listening ? widget.level : 0,
                  color: colors.primary,
                  innerRadius: widget.size / 2,
                ),
              ),
            ),
            // 2. The button. AnimatedScale (implicit animation) makes it
            //    swell a little with the voice level.
            AnimatedScale(
              scale: 1 + (widget.listening ? widget.level * 0.12 : 0),
              duration: const Duration(milliseconds: 120),
              child: SizedBox.square(
                dimension: widget.size,
                child: FloatingActionButton(
                  heroTag: null, // several FABs may exist on screen
                  shape: const CircleBorder(),
                  backgroundColor: widget.listening
                      ? colors.error
                      : colors.primary,
                  foregroundColor: widget.listening
                      ? colors.onError
                      : colors.onPrimary,
                  onPressed: widget.onPressed,
                  child: Icon(
                    widget.listening ? Icons.stop_rounded : Icons.mic,
                    size: widget.size * 0.45,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Draws expanding, fading rings around the mic.
class RipplePainter extends CustomPainter {
  /// Creates the painter.
  RipplePainter({
    required this.progress,
    required this.level,
    required this.color,
    required this.innerRadius,
  });

  /// Position in the repeating animation, 0.0–1.0.
  final double progress;

  /// Voice loudness, 0.0–1.0 (louder = wider rings).
  final double level;

  /// Ring colour.
  final Color color;

  /// Radius of the button (rings start here).
  final double innerRadius;

  /// Number of rings.
  static const int rings = 3;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress == 0 && level == 0) return; // idle: draw nothing
    final Offset center = size.center(Offset.zero);
    final double maxRadius = size.shortestSide / 2;
    final double spread = (maxRadius - innerRadius) * (0.6 + 0.4 * level);

    for (int i = 0; i < rings; i++) {
      // Each ring is a third of a cycle behind the previous one.
      final double t = (progress + i / rings) % 1.0;
      final double radius = innerRadius + spread * t;
      // Fade out as the ring grows (ease-out so it disappears smoothly).
      final double opacity = (1 - t) * (1 - t) * 0.35;
      canvas.drawCircle(
        center,
        radius,
        Paint()..color = color.withValues(alpha: opacity),
      );
    }
    // A thin steady ring that shows the current loudness.
    canvas.drawCircle(
      center,
      innerRadius + 6 + 18 * level,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..color = color.withValues(alpha: 0.5 + 0.5 * math.min(level, 1)),
    );
  }

  @override
  bool shouldRepaint(RipplePainter old) =>
      old.progress != progress ||
      old.level != level ||
      old.color != color ||
      old.innerRadius != innerRadius;
}
