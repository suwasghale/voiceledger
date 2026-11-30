import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voiceledger/app.dart';
import 'package:voiceledger/data/app_repositories.dart';

import '../fakes/fake_repositories.dart';
import 'test_database.dart';

/// Sets the fake screen size in logical pixels (dp) for one test.
void useScreen(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Builds the whole app with in-memory fake repositories and a fixed
/// clock ([testNow] unless [now] is given), then waits until the first
/// load and all animations have finished.
Future<AppRepositories> pumpApp(
  WidgetTester tester, {
  AppRepositories? repositories,
  DateTime? now,
}) async {
  final DateTime fixedNow = now ?? testNow;
  final AppRepositories repos =
      repositories ?? fakeRepositories(clock: () => fixedNow);
  await tester.pumpWidget(
    VoiceLedgerApp(repositories: repos, clock: () => fixedNow),
  );
  await tester.pumpAndSettle();
  return repos;
}
