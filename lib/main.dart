/// Entry point of the VoiceLedger app.
///
/// `main()` is the first Dart function that runs. It creates the
/// database and repositories, then calls [runApp] with the root widget,
/// which becomes the top of the *widget tree*.
library;

import 'package:material_ui/material_ui.dart';

import 'app.dart';
import 'data/app_repositories.dart';
import 'data/database_helper.dart';

void main() {
  // Needed before using plugins (sqflite) outside a widget.
  WidgetsFlutterBinding.ensureInitialized();

  // One database for the whole app. It is opened on first use.
  final DatabaseHelper database = DatabaseHelper();

  runApp(VoiceLedgerApp(repositories: AppRepositories.sqlite(database)));
}
