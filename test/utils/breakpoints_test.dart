import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/utils/breakpoints.dart';

/// Unit tests: plain Dart logic, no widgets, run in milliseconds.
void main() {
  group('Breakpoints.fromWidth', () {
    test('phone portrait widths are compact', () {
      expect(Breakpoints.fromWidth(360), ScreenSize.compact);
      expect(Breakpoints.fromWidth(599.9), ScreenSize.compact);
    });

    test('600 dp up to 839 dp is medium (phone landscape, tablet portrait)',
        () {
      expect(Breakpoints.fromWidth(600), ScreenSize.medium);
      expect(Breakpoints.fromWidth(800), ScreenSize.medium);
      expect(Breakpoints.fromWidth(839), ScreenSize.medium);
    });

    test('840 dp and wider is expanded (tablet landscape)', () {
      expect(Breakpoints.fromWidth(840), ScreenSize.expanded);
      expect(Breakpoints.fromWidth(1280), ScreenSize.expanded);
    });
  });
}
