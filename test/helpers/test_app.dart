import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voiceledger/app.dart';
import 'package:voiceledger/data/app_repositories.dart';
import 'package:voiceledger/providers/settings_provider.dart';
import 'package:voiceledger/services/share_service.dart';
import 'package:voiceledger/services/speech_service.dart';

import '../fakes/fake_repositories.dart';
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

/// Builds the whole app with in-memory fake repositories, in-memory
/// settings and a fixed clock ([testNow] unless [now] is given), then
/// waits until the first load and all animations have finished.
Future<AppRepositories> pumpApp(
  WidgetTester tester, {
  AppRepositories? repositories,
  SettingsProvider? settings,
  ShareService? share,
  SpeechService? speech,
  DateTime? now,
}) async {
  final DateTime fixedNow = now ?? testNow;
  final AppRepositories repos =
      repositories ?? fakeRepositories(clock: () => fixedNow);
  await tester.pumpWidget(
    VoiceLedgerApp(
      repositories: repos,
      settings: settings ?? SettingsProvider(MemorySettingsStore()),
      share: share ?? FakeShareService(),
      speech: speech ?? FakeSpeechService(),
      clock: () => fixedNow,
    ),
  );
  await tester.pumpAndSettle();
  return repos;
}
