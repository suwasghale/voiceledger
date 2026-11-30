import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voiceledger/widgets/mic_button.dart';

void main() {
  Widget button({required bool listening, double level = 0}) => MaterialApp(
    home: Scaffold(
      body: Center(
        child: MicButton(listening: listening, level: level, onPressed: () {}),
      ),
    ),
  );

  RipplePainter painterOf(WidgetTester tester) {
    final CustomPaint paint = tester.widget(
      find.descendant(
        of: find.byType(MicButton),
        matching: find.byType(CustomPaint),
      ).first,
    );
    return paint.painter! as RipplePainter;
  }

  testWidgets('idle: mic icon, no ripples', (WidgetTester tester) async {
    await tester.pumpWidget(button(listening: false));
    expect(find.byIcon(Icons.mic), findsOneWidget);
    expect(find.bySemanticsLabel('Start listening'), findsOneWidget);
    expect(painterOf(tester).progress, 0);
  });

  testWidgets('listening: stop icon and the ripples keep moving', (
    WidgetTester tester,
  ) async {
    await tester.pumpWidget(button(listening: true, level: 0.8));
    expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
    expect(find.bySemanticsLabel('Stop listening'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 400));
    final double a = painterOf(tester).progress;
    await tester.pump(const Duration(milliseconds: 400));
    final double b = painterOf(tester).progress;
    expect(a, isNot(b)); // animating
    expect(painterOf(tester).level, 0.8);

    // Going back to idle stops the animation.
    await tester.pumpWidget(button(listening: false));
    await tester.pump(const Duration(milliseconds: 200));
    expect(painterOf(tester).progress, 0);
  });

  test('RipplePainter repaints only on changes', () {
    RipplePainter p(double progress) => RipplePainter(
      progress: progress,
      level: 0,
      color: Colors.green,
      innerRadius: 60,
    );
    expect(p(0.2).shouldRepaint(p(0.2)), isFalse);
    expect(p(0.2).shouldRepaint(p(0.3)), isTrue);
  });
}
