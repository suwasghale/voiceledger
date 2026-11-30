import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/utils/money_format.dart';
import 'package:voiceledger/widgets/budget_dialog.dart';
import 'package:voiceledger/widgets/safe_to_spend_ring.dart';

void main() {
  group('SafeToSpendRing', () {
    Widget ring({double progress = 0.3, VoidCallback? onTap}) => MaterialApp(
      home: Scaffold(
        body: Center(
          child: SafeToSpendRing(
            progress: progress,
            color: Colors.green,
            centerTitle: 'Safe to spend today',
            centerValue: 'Rs 700',
            centerSubtitle: 'of Rs 1,000 today',
            onTap: onTap,
          ),
        ),
      ),
    );

    testWidgets('shows its texts and animates to the end', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(ring());
      // Half-way through the 900 ms animation the arc is still growing…
      await tester.pump(const Duration(milliseconds: 300));
      final double halfway = _painterOf(tester).progress;
      expect(halfway, inExclusiveRange(0, 0.3));
      // …and at the end it reaches the target.
      await tester.pumpAndSettle();
      expect(_painterOf(tester).progress, closeTo(0.3, 1e-9));
      expect(find.text('Rs 700'), findsOneWidget);
    });

    testWidgets('a new value animates from the old one', (
      WidgetTester tester,
    ) async {
      await tester.pumpWidget(ring());
      await tester.pumpAndSettle();
      await tester.pumpWidget(ring(progress: 0.9));
      await tester.pump(const Duration(milliseconds: 100));
      expect(_painterOf(tester).progress, inExclusiveRange(0.3, 0.9));
      await tester.pumpAndSettle();
      expect(_painterOf(tester).progress, closeTo(0.9, 1e-9));
    });

    testWidgets('tapping calls onTap and it has a screen-reader label', (
      WidgetTester tester,
    ) async {
      int taps = 0;
      await tester.pumpWidget(ring(onTap: () => taps++));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(SafeToSpendRing));
      expect(taps, 1);
      expect(
        find.bySemanticsLabel(RegExp('Safe to spend today: Rs 700')),
        findsOneWidget,
      );
    });

    test('painter repaints only when something changed', () {
      SafeToSpendRingPainter p(double v) => SafeToSpendRingPainter(
        progress: v,
        color: Colors.green,
        trackColor: Colors.grey,
        strokeWidth: 18,
      );
      expect(p(0.5).shouldRepaint(p(0.5)), isFalse);
      expect(p(0.5).shouldRepaint(p(0.6)), isTrue);
    });
  });

  group('MoneyFormat', () {
    test('rupees with South-Asian grouping, decimals only when needed', () {
      expect(MoneyFormat.format(const Money(85000)), 'Rs 850');
      expect(MoneyFormat.format(const Money(85050)), 'Rs 850.50');
      expect(MoneyFormat.format(const Money(10000000)), 'Rs 1,00,000');
      expect(MoneyFormat.format(const Money(-120000)), '-Rs 1,200');
    });

    test('other currencies and the compact form', () {
      expect(MoneyFormat.format(const Money(450, currency: 'USD')), r'$4.50');
      expect(MoneyFormat.compact(const Money(1500000)), 'Rs 15K');
      expect(MoneyFormat.compact(const Money(12000000)), 'Rs 1.2L');
      expect(MoneyFormat.compact(const Money(85000)), 'Rs 850');
      expect(MoneyFormat.symbol('XYZ'), 'XYZ');
    });
  });

  test('BudgetDialog.validate()', () {
    expect(BudgetDialog.validate(''), 'Enter an amount');
    expect(BudgetDialog.validate('abc'), 'Numbers only, e.g. 30000');
    expect(BudgetDialog.validate('0'), 'The budget must be more than 0');
    expect(BudgetDialog.validate('999999999'), 'That looks too big');
    expect(BudgetDialog.validate('30,000'), isNull);
  });
}

SafeToSpendRingPainter _painterOf(WidgetTester tester) {
  final CustomPaint paint = tester.widget(
    find.descendant(
      of: find.byType(SafeToSpendRing),
      matching: find.byType(CustomPaint),
    ),
  );
  return paint.painter! as SafeToSpendRingPainter;
}
