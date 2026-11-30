import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/services/accelerometer_service.dart';
import 'package:voiceledger/utils/shake_detector.dart';

/// Shake rules: threshold, two jolts within a window, same-jolt merging,
/// cooldown after a shake.
void main() {
  const double g = ShakeDetector.gravity;

  /// A reading of [gs] g straight along x at time [t] ms.
  AccelSample at(int t, double gs) => AccelSample(gs * g, 0, 0, t);

  /// Phone lying still: about 1 g.
  AccelSample still(int t) => AccelSample(0, 0, g, t);

  test('gForce: lying still is about 1 g', () {
    expect(ShakeDetector.gForce(still(0)), closeTo(1, 1e-9));
    expect(ShakeDetector.gForce(const AccelSample(3, 4, 0, 0)), closeTo(5 / g, 1e-9));
  });

  test('two strong jolts within the window = one shake', () {
    final ShakeDetector d = ShakeDetector();
    expect(d.add(at(0, 3)), isFalse); // first jolt
    expect(d.add(still(100)), isFalse);
    expect(d.add(at(300, 3)), isTrue); // second jolt → shake!
  });

  test('gentle movement (walking, putting the phone down) is ignored', () {
    final ShakeDetector d = ShakeDetector();
    for (int t = 0; t < 2000; t += 20) {
      expect(d.add(at(t, 1.8)), isFalse);
    }
  });

  test('readings close together are ONE jolt, not two', () {
    final ShakeDetector d = ShakeDetector();
    expect(d.add(at(0, 3)), isFalse);
    expect(d.add(at(20, 3.2)), isFalse); // same jolt (20 ms later)
    expect(d.add(at(60, 2.9)), isFalse); // still the same jolt
    expect(d.add(at(400, 3)), isTrue); // a real second jolt
  });

  test('jolts too far apart do not count together', () {
    final ShakeDetector d = ShakeDetector();
    expect(d.add(at(0, 3)), isFalse);
    expect(d.add(at(1500, 3)), isFalse); // window passed: starts again
    expect(d.add(at(1800, 3)), isTrue);
  });

  test('cooldown: shaking on does not fire again for 2 seconds', () {
    final ShakeDetector d = ShakeDetector();
    d.add(at(0, 3));
    expect(d.add(at(300, 3)), isTrue);
    expect(d.add(at(600, 3)), isFalse);
    expect(d.add(at(900, 3)), isFalse);
    expect(d.add(at(1900, 3)), isFalse); // still cooling down
    expect(d.add(at(2400, 3)), isFalse); // first jolt of a new shake
    expect(d.add(at(2700, 3)), isTrue);
  });

  test('settings are adjustable', () {
    final ShakeDetector d = ShakeDetector(thresholdG: 1.5, minJolts: 3);
    expect(d.add(at(0, 2)), isFalse);
    expect(d.add(at(200, 2)), isFalse);
    expect(d.add(at(400, 2)), isTrue);
  });
}
