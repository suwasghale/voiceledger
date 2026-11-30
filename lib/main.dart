/// Entry point of the VoiceLedger app.
///
/// `main()` is the first Dart function that runs. It calls [runApp] with the
/// root widget, which becomes the top of the *widget tree*. Everything you
/// see on screen is a widget somewhere below [VoiceLedgerApp].
library;

import 'package:material_ui/material_ui.dart';

import 'app.dart';

void main() {
  // Later phases will open the database and load settings here before
  // runApp() (that is why app start-up code lives in main, not in a widget).
  runApp(const VoiceLedgerApp());
}
