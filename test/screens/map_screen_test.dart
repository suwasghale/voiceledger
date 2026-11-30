import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voiceledger/data/app_repositories.dart';
import 'package:voiceledger/models/expense_draft.dart';
import 'package:voiceledger/models/money.dart';
import 'package:voiceledger/utils/map_projection.dart';
import 'package:voiceledger/widgets/offline_map.dart';

import '../fakes/fake_repositories.dart';
import '../fakes/fake_services.dart';
import '../helpers/test_app.dart';

/// The Map tab without a Google Maps key: offline map, list, "Open in
/// Maps", the month / all-time toggle and the empty state.
void main() {
  final DateTime now = DateTime(2026, 11, 30, 18);

  /// Two located expenses this month, one last month, one without a place.
  Future<AppRepositories> seeded() async {
    final AppRepositories repos = fakeRepositories(clock: () => now);
    await repos.expenses.add(
      ExpenseDraft(
        amount: const Money(85000),
        categoryId: 1,
        dateTime: DateTime(2026, 11, 30, 13),
        description: 'lunch in thamel',
        lat: 27.7149,
        lng: 85.3123,
      ),
    );
    await repos.expenses.add(
      ExpenseDraft(
        amount: const Money(30000),
        categoryId: 3,
        dateTime: DateTime(2026, 11, 29, 21),
        description: 'taxi to patan',
        lat: 27.6727,
        lng: 85.3250,
      ),
    );
    await repos.expenses.add(
      ExpenseDraft(
        amount: const Money(50000),
        categoryId: 1,
        dateTime: DateTime(2026, 10, 12, 12),
        description: 'pokhara dinner',
        lat: 28.2096,
        lng: 83.9856,
      ),
    );
    await repos.expenses.add(
      ExpenseDraft(
        amount: const Money(10000),
        categoryId: 1,
        dateTime: DateTime(2026, 11, 30, 9),
        description: 'no place',
      ),
    );
    return repos;
  }

  Future<FakeServices> openMap(
    WidgetTester tester, {
    AppRepositories? repos,
    Size size = const Size(400, 900),
  }) async {
    useScreen(tester, size);
    final FakeServices services = FakeServices();
    await pumpApp(
      tester,
      repositories: repos ?? await seeded(),
      services: services,
      now: now,
    );
    await tester.tap(find.text('Map').last);
    await tester.pumpAndSettle();
    return services;
  }

  testWidgets('no located expenses → explains how to turn location on', (
    WidgetTester tester,
  ) async {
    await openMap(tester, repos: fakeRepositories(clock: () => now));
    expect(find.text('No places this month'), findsOneWidget);
    expect(find.textContaining('Save location with expenses'), findsOneWidget);
  });

  testWidgets('offline map shows this month\'s located expenses only', (
    WidgetTester tester,
  ) async {
    await openMap(tester);
    expect(find.byType(OfflineMap), findsOneWidget);
    expect(find.textContaining('no Google Maps key'), findsOneWidget);
    final OfflineMap map = tester.widget(find.byType(OfflineMap));
    expect(map.dots, hasLength(2));
    expect(find.text('Lunch in thamel'), findsOneWidget);
    expect(find.text('Taxi to patan'), findsOneWidget);
    expect(find.text('No place'), findsNothing); // has no location
    expect(find.text('Pokhara dinner'), findsNothing); // last month
  });

  testWidgets('"All time" adds older places', (WidgetTester tester) async {
    await openMap(tester);
    await tester.tap(find.text('All time'));
    await tester.pumpAndSettle();
    final OfflineMap map = tester.widget(find.byType(OfflineMap));
    expect(map.dots, hasLength(3));
    expect(find.text('Pokhara dinner'), findsOneWidget);
  });

  testWidgets('select a row, then "Open in Maps" uses the channel', (
    WidgetTester tester,
  ) async {
    final FakeServices services = await openMap(tester);
    await tester.tap(find.text('Taxi to patan'));
    await tester.pumpAndSettle();
    final OfflineMap map = tester.widget(find.byType(OfflineMap));
    expect(map.selectedId, isNotNull);

    await tester.tap(find.text('Open in Maps'));
    await tester.pump();
    expect(services.maps.opened.single.lat, 27.6727);
    expect(services.maps.opened.single.lng, 85.3250);
    expect(services.maps.opened.single.label, contains('taxi to patan'));
  });

  testWidgets('tapping a dot on the map selects it', (
    WidgetTester tester,
  ) async {
    await openMap(tester);
    final Rect box = tester.getRect(find.byType(OfflineMap));
    final OfflineMap before = tester.widget(find.byType(OfflineMap));
    expect(before.selectedId, isNull);
    // Work out where the map draws the Thamel dot, the same way it does.
    final MapProjection projection = MapProjection(<({double lat, double lng})>[
      for (final MapDot d in before.dots) (lat: d.lat, lng: d.lng),
    ]);
    final MapDot thamel = before.dots.firstWhere((MapDot d) => d.lat > 27.7);
    await tester.tapAt(
      box.topLeft + projection.project(thamel.lat, thamel.lng, box.size),
    );
    await tester.pumpAndSettle();
    final OfflineMap after = tester.widget(find.byType(OfflineMap));
    expect(after.selectedId, thamel.id);
    expect(find.text('Open in Maps'), findsOneWidget);
  });

  testWidgets('tablet: map and list side by side', (WidgetTester tester) async {
    await openMap(tester, size: const Size(1200, 800));
    final Rect map = tester.getRect(find.byType(OfflineMap));
    final Rect row = tester.getRect(find.text('Taxi to patan'));
    expect(row.left, greaterThan(map.right - 1)); // list is to the right
  });
}
