import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/data/app_repositories.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/services/home_widget_service.dart';
import 'package:voiceledger/utils/budget_calculator.dart';
import 'package:voiceledger/utils/money_format.dart';

import '../fakes/fake_repositories.dart';
import '../fakes/fake_services.dart';
import '../helpers/test_app.dart';
import '../helpers/test_database.dart';

/// The home-screen widget: what it shows, the platform channel, and that
/// the app keeps it up to date.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final DateTime now = DateTime(2026, 12, 1, 10); // 31 days left

  SafeToSpend safe({int today = 0, int month = 0}) =>
      BudgetCalculator.safeToSpend(
        budget: Money.fromMajor(31000), // Rs 1,000 a day in December
        spentThisMonth: Money.fromMajor(month.toDouble()),
        spentToday: Money.fromMajor(today.toDouble()),
        now: now,
      );

  group('HomeWidgetData.from', () {
    test('no budget yet', () {
      final HomeWidgetData d = HomeWidgetData.from(null, now: now);
      expect(d.level, WidgetLevel.none);
      expect(d.amount, 'No budget');
      expect(d.day, '2026-12-01');
    });

    test('plenty left → green, with allowance and days left', () {
      final SafeToSpend s = safe(today: 200, month: 200);
      final HomeWidgetData d = HomeWidgetData.from(s, now: now);
      expect(d.title, 'Safe to spend today');
      expect(d.amount, MoneyFormat.format(s.safeToday));
      expect(
        d.subtitle,
        'of ${MoneyFormat.format(s.dailyAllowance)} today · 31 days left',
      );
      expect(d.progress, 20);
      expect(d.level, WidgetLevel.ok);
    });

    test('75 % used → orange', () {
      expect(
        HomeWidgetData.from(safe(today: 800, month: 800), now: now).level,
        WidgetLevel.warning,
      );
    });

    test('over today → red, "Over today by" and a positive amount', () {
      final SafeToSpend s = safe(today: 1500, month: 1500);
      final HomeWidgetData d = HomeWidgetData.from(s, now: now);
      expect(d.title, 'Over today by');
      expect(d.amount, MoneyFormat.format(-s.safeToday));
      expect(d.level, WidgetLevel.over);
      expect(d.progress, 100);
    });

    test('over the whole month', () {
      final HomeWidgetData d = HomeWidgetData.from(
        safe(today: 0, month: 32000),
        now: now,
      );
      expect(d.subtitle, startsWith('Over the monthly budget by'));
      expect(d.level, WidgetLevel.over);
    });

    test('toMap is what Kotlin reads', () {
      expect(HomeWidgetData.from(null, now: now).toMap().keys, <String>[
        'title',
        'amount',
        'subtitle',
        'progress',
        'level',
        'day',
      ]);
      expect(HomeWidgetData.from(null, now: now).toMap()['level'], 'none');
    });
  });

  group('PlatformHomeWidgetService (channel)', () {
    final TestDefaultBinaryMessenger messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    tearDown(
      () => messenger.setMockMethodCallHandler(
        PlatformHomeWidgetService.channel,
        null,
      ),
    );

    test('update sends the map; requestPin and count answer', () async {
      final List<MethodCall> calls = <MethodCall>[];
      messenger.setMockMethodCallHandler(PlatformHomeWidgetService.channel, (
        MethodCall call,
      ) async {
        calls.add(call);
        return switch (call.method) {
          'requestPin' => true,
          'count' => 2,
          _ => null,
        };
      });
      const PlatformHomeWidgetService service = PlatformHomeWidgetService();
      await service.update(HomeWidgetData.from(null, now: now));
      expect(calls.single.method, 'update');
      expect(
        (calls.single.arguments as Map<Object?, Object?>)['amount'],
        'No budget',
      );
      expect(await service.requestPin(), isTrue);
      expect(await service.count(), 2);
    });

    test('a launcher that cannot pin answers false', () async {
      messenger.setMockMethodCallHandler(
        PlatformHomeWidgetService.channel,
        (MethodCall call) async => null,
      );
      expect(await const PlatformHomeWidgetService().requestPin(), isFalse);
    });
  });

  group('HomeWidgetUpdater', () {
    test('sends only when the texts change', () async {
      final FakeHomeWidgetService fake = FakeHomeWidgetService();
      final HomeWidgetUpdater updater = HomeWidgetUpdater(
        fake,
        clock: () => now,
      );
      await updater.budgetChanged(safe(today: 100));
      await updater.budgetChanged(safe(today: 100)); // same → not sent
      await updater.budgetChanged(safe(today: 300));
      expect(fake.updates, hasLength(2));
      expect(updater.lastSent, fake.updates.last);
    });

    test('no widget plugin (e.g. desktop) is ignored', () async {
      final HomeWidgetUpdater updater = HomeWidgetUpdater(
        _ThrowingWidgetService(),
        clock: () => now,
      );
      await expectLater(updater.budgetChanged(null), completes);
    });
  });

  group('in the app', () {
    testWidgets('the widget gets "Safe to spend" as soon as the app starts', (
      WidgetTester tester,
    ) async {
      final AppRepositories repos = fakeRepositories(clock: () => testNow);
      await repos.budgets.setForMonth(testNow, Money.fromMajor(30000));
      final FakeServices services = FakeServices();
      await pumpApp(tester, repositories: repos, services: services);

      final HomeWidgetData last = services.homeWidget.updates.last;
      expect(last.title, 'Safe to spend today');
      expect(last.level, WidgetLevel.ok);
      expect(last.day, '2026-11-30');
    });

    for (final bool canPin in <bool>[true, false]) {
      testWidgets('Settings → add widget (launcher can pin: $canPin)', (
        WidgetTester tester,
      ) async {
        useScreen(tester, const Size(420, 1600));
        final FakeServices services = FakeServices();
        services.homeWidget.canPin = canPin;
        await pumpApp(tester, services: services);
        await tester.tap(find.byTooltip('Settings'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Add "Safe to spend" widget'));
        await tester.pumpAndSettle();

        expect(services.homeWidget.pinRequests, 1);
        expect(
          find.textContaining(
            canPin ? 'Confirm on the home screen' : 'Long-press an empty spot',
          ),
          findsOneWidget,
        );
      });
    }
  });
}

class _ThrowingWidgetService implements HomeWidgetService {
  @override
  Future<void> update(HomeWidgetData data) =>
      throw MissingPluginException('no widget plugin');

  @override
  Future<bool> requestPin() async => false;

  @override
  Future<int> count() async => 0;
}
