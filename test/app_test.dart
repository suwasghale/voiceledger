import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voiceledger/routes.dart';

import 'helpers/test_app.dart';

/// Widget tests: build the real widgets in a fake screen and check what
/// the user would see. They run on the laptop, no phone needed.
void main() {
  testWidgets('phone portrait: bottom NavigationBar with 5 tabs',
      (WidgetTester tester) async {
    useScreen(tester, const Size(390, 844));
    await pumpApp(tester);

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byType(NavigationRail), findsNothing);
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    expect(find.text('Set budget'), findsOneWidget);
  });

  testWidgets('tapping a tab changes the page and the app bar title',
      (WidgetTester tester) async {
    useScreen(tester, const Size(390, 844));
    await pumpApp(tester);

    await tester.tap(find.text('People'));
    await tester.pumpAndSettle();

    // Title in the AppBar + label in the NavigationBar.
    expect(
      find.descendant(of: find.byType(AppBar), matching: find.text('People')),
      findsOneWidget,
    );
    expect(find.text('No shared expenses yet'), findsOneWidget);
  });

  testWidgets('phone landscape: NavigationRail and no overflow',
      (WidgetTester tester) async {
    // Galaxy A5 (2017) in landscape is about 640 x 360 dp.
    useScreen(tester, const Size(640, 360));
    await pumpApp(tester);

    expect(find.byType(NavigationRail), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
    // A RenderFlex overflow would be reported as an exception.
    expect(tester.takeException(), isNull);
  });

  testWidgets('tablet landscape: extended rail shows labels beside icons',
      (WidgetTester tester) async {
    useScreen(tester, const Size(1280, 800));
    await pumpApp(tester);

    final NavigationRail rail = tester.widget(find.byType(NavigationRail));
    expect(rail.extended, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('settings button opens the Settings route and back returns',
      (WidgetTester tester) async {
    useScreen(tester, const Size(390, 844));
    await pumpApp(tester);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Default monthly budget'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Set budget'), findsOneWidget);
  });

  testWidgets('unknown route name shows the Not Found page',
      (WidgetTester tester) async {
    useScreen(tester, const Size(390, 844));
    await pumpApp(tester);

    final BuildContext context = tester.element(find.byType(Scaffold).first);
    unawaited(Navigator.pushNamed(context, '/does-not-exist'));
    await tester.pumpAndSettle();

    expect(find.text('Page not found'), findsWidgets);
    expect(Routes.home, '/');
  });

  testWidgets('accessibility: 200% system font size does not overflow',
      (WidgetTester tester) async {
    useScreen(tester, const Size(390, 844));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await pumpApp(tester);
    expect(find.text('Set budget'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dark theme builds without errors', (WidgetTester tester) async {
    useScreen(tester, const Size(390, 844));
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);

    await pumpApp(tester);
    final BuildContext context = tester.element(find.byType(NavigationBar));
    expect(Theme.of(context).brightness, Brightness.dark);
  });
}
