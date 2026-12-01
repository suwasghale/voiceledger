# VoiceLedger – video plan (9 minutes)

Screencast in **720p or higher**, in **your own voice**. Only what is shown
in the video earns marks, so every feature appears at least once. Each row
says what to show, what to say, and which syllabus unit (U1–U6) or rubric
criterion it proves.

## Before recording

* **Data**: start from a fresh install, then add a few realistic expenses
  (lunch split with Aarav, groceries, taxi) so lists are not empty. Set a
  monthly budget (e.g. Rs 30,000) so the ring shows a number.
* **Backend** for the sync part:
  `cd backend; .venv\Scripts\python.exe manage.py runserver 0.0.0.0:8000`
  and `manage.py seed_demo --email <the e-mail you register with>`.
* **Devices**: the Samsung phone (voice, shake, camera, widget) and the
  tablet emulator `VL_Tablet_API37` (landscape, master–detail).
* **Recording the phone**: `adb shell screenrecord /sdcard/demo.mp4`
  (up to 3 minutes per file; `adb pull /sdcard/demo.mp4`), or film it.
  **Recording the laptop** (emulator + VS Code): Xbox Game Bar
  (`Win + Alt + R`) or OBS Studio.
* VS Code: large font (Ctrl + =), close unrelated tabs, open the files
  listed below in this order.

## Timeline

### 0:00 – 0:30 · Introduction

| Show | Say |
|---|---|
| App icon on the phone → splash screen → Home | "VoiceLedger logs an expense from one tap and two seconds of speech. Expense apps are abandoned because typing takes 6–10 taps." |

### 0:30 – 4:30 · Demo (phone, then tablet)

| Time | Show | Proves |
|---|---|---|
| 0:30 | Tap **Speak**, say *"Paid 850 for lunch and coffee, split with Aarav"* → live text while speaking → confirmation card (edit the category) → Save → SnackBar **Undo** | voice via native SpeechRecognizer (advanced technique), haptics, U3 SnackBar |
| 1:10 | Say *"Spent 1200 on groceries and 300 on taxi"* → two cards | parser: several items |
| 1:30 | Home: the **Safe to spend** ring animates; tap the ring → month view; swipe an expense away → Undo | CustomPainter + animation, Dismissible, U4 setState |
| 1:55 | **+** → manual form: wrong amount shows the error, pick category (dropdown), Card (radio), "every month" (checkbox), date picker → Save → result SnackBar | U3 Form, validation, Navigator push/pop with a result |
| 2:20 | **History**: search "taxi", a category chip, long-press → Edit/Share/Delete; open one expense (Hero animation) → add a **receipt photo** with the camera → full-screen zoom | U4 ListView.builder, U3 named route with arguments, camera |
| 2:50 | **Categories** grid → tap Food → filtered History | U4 GridView, route arguments |
| 3:05 | **People**: "Aarav owes you Rs 425" → Settle up → share sheet | many-to-many splits, native share intent |
| 3:20 | Shake the phone → voice capture opens. Settings: Save location on → **Map** tab (dots by category, Open in Maps) | accelerometer EventChannel, GPS |
| 3:45 | Daily reminder: *Send a test reminder* → tap the notification → voice opens. Home-screen **widget**: mic opens voice | AlarmManager + notification, AppWidgetProvider |
| 4:00 | Settings → **Account & sync**: register → synced; "Shared with you" shows aarav's lunch → it is in History as *Shared by aarav* | U5 HTTP + JSON, own REST API, sharing between users |
| 4:15 | Tablet emulator in **landscape**: navigation rail, History and People master–detail; switch to **dark** theme; the Material vs Cupertino demo | layout on phone + tablet, portrait + landscape, U2 Material vs Cupertino |

### 4:30 – 8:30 · Code walkthrough (VS Code)

| Time | File | Say |
|---|---|---|
| 4:30 | `pubspec.yaml`, folder tree | packages and why (README table), assets: font, images in 1x/2x/3x (U2) |
| 4:45 | `lib/main.dart`, `lib/app.dart` | `main()` → `runApp` → root of the widget tree; `MultiProvider`: SettingsProvider → ExpenseProvider → BudgetProvider (ProxyProvider) (U1, U4) |
| 5:15 | `lib/routes.dart`, `lib/screens/expense_form/open_expense_form.dart` | named routes in one file; switch pattern on arguments; `Navigator.push<Expense>` waits for `Navigator.pop(context, saved)` (U3) |
| 5:40 | `lib/parser/expense_parser.dart` | pure Dart, regular expressions; then `test/parser/expense_parser_test.dart`: 57 sentences |
| 6:00 | `lib/data/migrations.dart`, `lib/data/repositories/sqlite_expense_repository.dart` | tables, foreign keys, CHECK, indices; `db.transaction`: expense + splits + sync queue together; repository *interface* → fake in tests (U6) |
| 6:30 | `lib/services/api_client.dart`, `lib/services/sync_service.dart`, `lib/screens/sync/sync_screen.dart` (`SharedWithMeList`), `backend/api/views.py` | `http` POST with JSON, `fromJson` into a model class, errors → sealed `ApiException`; offline-first push then pull; **FutureBuilder** loading / error + Retry / data (U5) |
| 7:10 | `android/.../channels/SpeechChannel.kt` + `lib/services/speech_service.dart` | MethodChannel (start/stop) + EventChannel (live words, loudness): Dart ↔ Kotlin |
| 7:35 | `AccelerometerChannel.kt` + `lib/utils/shake_detector.dart`; `widget/SafeToSpendWidget.kt` | sensor stream, threshold + two jolts + cooldown (unit-tested); widget drawn by the launcher with RemoteViews |
| 7:55 | `lib/widgets/safe_to_spend_ring.dart` | `CustomPainter` arcs + `AnimationController` |
| 8:10 | `lib/data/settings_store.dart` | SharedPreferences for settings (U6) |

### 8:30 – 9:00 · Quality, Git and release

| Show | Say |
|---|---|
| Terminal: `flutter test` (382 pass), `dart run tool/coverage_summary.dart` (95 %), GitHub **Actions** green tick, `docs/TESTING.md` | unit, widget, integration and API tests; CI on every push |
| `git log --oneline --graph` (feature branches merged into main) | a branch per phase, regular commits |
| `docs/RELEASE.md`, `flutter build appbundle --release` | signed release, Play Console overview (U6) |

## Rubric checklist (tick while editing the video)

- [ ] **Version control & testing** – branches/merges graph, test run, coverage, CI
- [ ] **Layout & design** – phone + tablet, portrait + landscape, dark mode, ring painter, Hero, animations
- [ ] **Data persistence** – relations (splits), local SQLite, sync + shared with another user
- [ ] **Programming** – Provider, repository interfaces, sealed classes, records, platform channels, parser
- [ ] **Hardware & sensors** – microphone, accelerometer, GPS, camera, vibration, notifications, widget
- [ ] Syllabus U1–U6 each shown at least once (see the U-tags above)
