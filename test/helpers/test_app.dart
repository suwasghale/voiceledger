import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voiceledger/app.dart';
import 'package:voiceledger/data/app_repositories.dart';
import 'package:voiceledger/providers/settings_provider.dart';

import '../fakes/fake_repositories.dart';
import '../fakes/fake_services.dart';
import '../fakes/fake_share_service.dart';
import '../fakes/fake_speech_service.dart';
import '../fakes/memory_settings_store.dart';
import 'test_database.dart';

/// Sets the fake screen size in logical pixels (dp) for one test.
void useScreen(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Builds the whole app with in-memory fake repositories, fake native
/// services, in-memory settings and a fixed clock ([testNow] unless [now]
/// is given), then waits until the first load and animations have finished.
///
/// Pass [services] to inspect the fakes; [share] / [speech] are shortcuts
/// kept for older tests.
Future<AppRepositories> pumpApp(
  WidgetTester tester, {
  AppRepositories? repositories,
  SettingsProvider? settings,
  FakeServices? services,
  FakeShareService? share,
  FakeSpeechService? speech,
  DateTime? now,
}) async {
  final DateTime fixedNow = now ?? testNow;
  final AppRepositories repos =
      repositories ?? fakeRepositories(clock: () => fixedNow);
  final FakeServices fakes =
      services ?? FakeServices(share: share, speech: speech);
  await tester.pumpWidget(
    VoiceLedgerApp(
      repositories: repos,
      services: fakes.app,
      settings: settings ?? SettingsProvider(MemorySettingsStore()),
      clock: () => fixedNow,
    ),
  );
  await tester.pumpAndSettle();
  return repos;
}
