import 'dart:math' as math;

import '../services/accelerometer_service.dart';

/// Decides, reading by reading, whether the phone was *shaken* on purpose.
///
/// Pure Dart, so every rule is unit-tested without a phone:
/// * **threshold** – the total acceleration must exceed [thresholdG] times
///   gravity (a phone lying still measures exactly 1 g). Walking or putting
///   the phone down stays below 2 g; a firm shake goes well above 2.5 g;
/// * **several jolts** – one bump is not a shake: we need [minJolts] peaks
///   within [window]. Readings closer than [joltGapMs] belong to the same
///   jolt and count once;
/// * **debounce / cooldown** – after a shake, ignore everything for
///   [cooldown], so one long shake opens the voice sheet only once.
class ShakeDetector {
  /// Creates a detector (defaults tuned on the test phone).
  ShakeDetector({
    this.thresholdG = 2.5,
    this.minJolts = 2,
    this.window = const Duration(milliseconds: 800),
    this.cooldown = const Duration(seconds: 2),
    this.joltGapMs = 120,
  });

  /// Standard gravity, m/s².
  static const double gravity = 9.80665;

  /// Minimum force in g for a reading to count as a jolt.
  final double thresholdG;

  /// Jolts needed within [window].
  final int minJolts;

  /// Time in which the jolts must happen.
  final Duration window;

  /// Quiet time after a detected shake.
  final Duration cooldown;

  /// Readings closer than this are the same jolt.
  final int joltGapMs;

  int? _firstJoltMs;
  int? _lastJoltMs;
  int? _lastShakeMs;
  int _jolts = 0;

  /// Total acceleration of [s] in g: √(x² + y² + z²) ÷ 9.81.
  static double gForce(AccelSample s) =>
      math.sqrt(s.x * s.x + s.y * s.y + s.z * s.z) / gravity;

  /// Feeds one reading; returns true exactly when a shake is recognised.
  bool add(AccelSample s) {
    final int t = s.timeMs;
    if (_lastShakeMs != null && t - _lastShakeMs! < cooldown.inMilliseconds) {
      return false; // still cooling down
    }
    if (gForce(s) < thresholdG) return false; // too gentle
    if (_lastJoltMs != null && t - _lastJoltMs! < joltGapMs) {
      return false; // same jolt as the previous reading
    }
    _lastJoltMs = t;

    if (_firstJoltMs == null || t - _firstJoltMs! > window.inMilliseconds) {
      _firstJoltMs = t; // start counting again
      _jolts = 1;
      return false;
    }
    _jolts++;
    if (_jolts >= minJolts) {
      _lastShakeMs = t;
      _firstJoltMs = null;
      _jolts = 0;
      return true;
    }
    return false;
  }
}
