/// Entry point of the VoiceLedger app.
///
/// `main()` is the first Dart function that runs. It prepares the
/// database, repositories and saved settings, then calls [runApp] with the
/// root widget, which becomes the top of the *widget tree*.
library;

import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/app_repositories.dart';
import 'data/database_helper.dart';
import 'data/settings_store.dart';
import 'providers/settings_provider.dart';
import 'services/app_services.dart';
import 'services/sync_session.dart';

Future<void> main() async {
  // Needed before using plugins (sqflite, shared_preferences) before runApp.
  WidgetsFlutterBinding.ensureInitialized();

  // Settings are read *before* the first frame, so the app opens directly
  // in the saved theme instead of flashing light → dark.
  final SettingsStore store = await SharedPreferencesStore.create(<String>{
    ...SettingsProvider.keys,
    ...SyncSession.keys, // server address, login token, last sync
  });

  // One database for the whole app. It is opened on first use.
  final DatabaseHelper database = DatabaseHelper();

  runApp(
    VoiceLedgerApp(
      repositories: AppRepositories.sqlite(database),
      // Speech, share, sensors, location, reminders: our Kotlin channels.
      services: AppServices.platform(),
      settings: SettingsProvider(store),
    ),
  );
}
