# VoiceLedger

**A zero-friction spoken expense and bill-split tracker for Android (phone + tablet).**

> Assessment project for SQA unit **J6TK 04 – Mobile Application Development**
> (SCQF level 7, LCCI GQ Diploma in Computing and IT). Built with Flutter & Dart.

🚧 *Work in progress – built phase by phase. See [docs/PHASE0_PLAN.md](docs/PHASE0_PLAN.md).*

## The problem

Most people stop using expense apps within a few weeks because logging one
expense takes 6–10 taps. VoiceLedger logs an expense with **one tap (or one
shake) and two seconds of speech**:

> "Paid 850 for lunch and coffee, split with Aarav"
> "Spent 1200 on groceries and 300 on taxi"

It understands the amount, category, description and the people you split
with, saves it, and updates a live **"Safe to spend today"** number.
Default currency: Nepalese rupee (Rs), configurable.

## What is new compared to Splitwise / normal expense apps

| | Typical apps | VoiceLedger |
|---|---|---|
| Logging an expense | form with 6–10 taps | one tap or a shake + a sentence |
| Several expenses at once | one at a time | "1200 on groceries and 300 on taxi" → 2 entries |
| Splitting a bill | separate app (Splitwise) | same sentence: "split with Aarav" |
| Daily guidance | monthly totals | "Safe to spend **today**" = budget left ÷ days left |
| Offline | often needs internet | Local ledger and parsing work offline. Speech depends on Android and the selected language. |
| Home screen | open the app | widget with today's number and a mic button |

## Features

Status: ✅ done · 🔜 planned

| Feature | Phase | Status |
|---|---|---|
| Responsive shell: bottom bar (phone) / side rail (tablet & landscape), light + dark theme, custom font | 1 | ✅ |
| Local relational database (sqflite): 6 tables, foreign keys, migrations, transactions, offline sync queue | 2 | ✅ |
| Natural-language expense parser (pure Dart, offline, 57 tests) + safe-to-spend and bill-split calculators | 3 | ✅ |
| Dashboard with animated "Safe to spend" ring (CustomPainter), today's list with swipe-to-delete + Undo, quick add by typing a sentence | 4 | ✅ |
| Manual add/edit form (validation, dropdown, radio, checkbox, date/time pickers, discard dialog), Settings saved with SharedPreferences (budget, currency, keywords, theme, reminder, shake), Material vs Cupertino demo | 5 | ✅ |
| History grouped by day with search + category filter, long-press menu (edit / share / delete), expense detail with Hero, Categories GridView with monthly totals, tablet master–detail | 6 | ✅ |
| Share through Android's share sheet via our own Kotlin platform channel (`ShareChannel.kt`) | 6 | ✅ |
| People with net balances ("Aarav owes you Rs 425"), person page with shared expenses, Settle up message via the share sheet, mark as settled (all or per expense) with Undo, add/edit/delete people, tablet master–detail | 7 | ✅ |
| Voice capture: Android `SpeechRecognizer` in Kotlin behind a MethodChannel + **EventChannel** (live partial text, loudness), runtime mic permission, pulsing mic (CustomPainter ripples), live parsing while you speak, editable confirmation cards, haptics, Undo, speech language setting | 8 | ✅ |
| **Shake to log** (accelerometer EventChannel + tested `ShakeDetector`: threshold, two jolts, cooldown; sensor off in background), **GPS/network location** saved with expenses (`LocationManager`, permission on demand), **daily reminder** (AlarmManager + notification + boot receiver; tapping it opens voice capture via a Kotlin → Dart call) | 9 | ✅ |
| **Receipt photos** with the camera or gallery (`image_picker`), copied into the app's private folder (`path_provider`), thumbnail + full-screen pinch-zoom viewer (Hero + `InteractiveViewer`), replace/remove with file clean-up, attach from the form. **Spending map**: Google Maps with category-coloured markers when a Maps key is configured, otherwise our own offline map (`CustomPainter`: metre grid, scale bar, dots sized by amount, tap to select) + "Open in Maps" through our Kotlin channel (`geo:` intent); This month / All time; map + list side by side on tablets | 10 | ✅ |
| **Sync & sharing with our own Django REST API** (`backend/`, token auth, 35 API tests): register/login, *offline-first* sync of the `sync_queue` (push oldest-first as idempotent upserts, then pull `?updated_since=` with *last write wins*), contacts linked to other users by e-mail/phone, **splits shared with me** appear as read-only expenses ("You owe aarav Rs 425"), `http` + JSON model classes, `FutureBuilder` loading/error/Retry, schema **v2** migration (`shared_from`) | 11 | ✅ |
| **Android home-screen widget** written in Kotlin (`AppWidgetProvider` + `RemoteViews`, no package): "Safe to spend today" with a progress bar that turns orange/red, light + dark colours, a **mic button that opens voice capture**, updates the moment an expense changes (Dart → `WidgetChannel` MethodChannel, values kept in native SharedPreferences so it works while the app is closed), warns when the figure is from an earlier day, and *Settings → Add widget* asks the launcher to pin it | 12 | ✅ |
| **App icon** (adaptive vector icon + Android 13 themed/monochrome layer, Play Store 512 px icon), **splash screen** (Android 12+ SplashScreen API and a launch background for older phones), **signed release build** (upload key from a git-ignored `key.properties`), [release guide](docs/RELEASE.md), [privacy policy](docs/PRIVACY.md), [video plan](docs/VIDEO_SCRIPT.md) | 14 | ✅ |

## Personal and trip reports

Use the keyboard on Home to try English, Nepali or Romanized examples. Select Nepali under Settings → Speech language for Android transcription. Review the amounts before saving.

The chart button opens Reports & trips. Weekly totals separate bills paid from personal shares. Outstanding balances cover all dates. Create a trip, enter its advance and link purchases paid by you. Choose Advance or Personal for each full bill. Tap a linked item to change funding or unlink it. Long press to attach a receipt. Save the closing ZIP for its CSV statement and receipt photos.

Export expenses as CSV for reading. Use a JSON backup for restoring an empty ledger. This unencrypted file excludes photos, preferences, credentials and the sync queue. Trip links and advances stay local. Release builds default to local use. See [release setup](docs/RELEASE.md) for the HTTPS server option.

## How voice capture works (platform channels)

```mermaid
sequenceDiagram
  participant UI as CaptureSheet (Dart)
  participant VC as VoiceController
  participant SS as PlatformSpeechService
  participant K as SpeechChannel.kt
  participant A as Android SpeechRecognizer
  UI->>VC: start()
  VC->>SS: isAvailable / ensurePermission (MethodChannel)
  SS->>K: requestPermission
  K-->>SS: true (after the system dialog)
  VC->>SS: events.listen (EventChannel onListen)
  VC->>SS: start(locale: en-IN)
  SS->>K: start
  K->>A: startListening(intent, partial results on)
  A-->>K: onReadyForSpeech / onRmsChanged / onPartialResults
  K-->>SS: {type: ready|level|partial, ...} (EventChannel)
  SS-->>VC: SpeechReady / SpeechLevel / SpeechPartial (sealed class)
  VC-->>UI: notifyListeners → live text + cards
  A-->>K: onResults
  K-->>SS: {type: final, text}
  SS-->>VC: SpeechFinal → phase done → parse → confirm → save
```

Files: `android/app/src/main/kotlin/com/suwasghale/voiceledger/channels/SpeechChannel.kt`,
`PermissionHelper.kt`, `MainActivity.kt`; `lib/services/speech_service.dart`, `lib/providers/voice_controller.dart`,
`lib/widgets/capture_sheet.dart`, `lib/widgets/mic_button.dart`.

## How the voice parser works

`lib/parser/expense_parser.dart` – rule-based, offline, pure Dart:

1. **Normalise** (`text_normalizer.dart`): lower-case; `Rs. 1,200` / `rs1200` / `NPR 1200` → `rs 1200`;
   `1,00,000` → `100000`; `1.5k` → `1500`; `two hundred and fifty` → `250`.
2. **Sentence-wide parts**: "split with A and B", "paid by X" / "X paid…" (`people_extractor.dart`),
   "every month" / "monthly", "yesterday".
3. **Cut into items** at "and", ",", ";", "plus" – pieces without a number are glued to a neighbour,
   so "lunch and coffee" stays one item.
4. **Per item**: the amount (`amount_extractor.dart`: a number with a currency word wins, otherwise the
   largest), the description (action words like "paid … for" removed) and the category
   (`category_matcher.dart`: whole-word keyword match, longest keyword first, plurals accepted).

Bill splits (`lib/utils/split_calculator.dart`): everyone pays an equal share; leftover paisa are paid
by me, never by friends. Safe to spend (`lib/utils/budget_calculator.dart`):
daily allowance = (budget − spent before today) ÷ days left including today, rounded down;
safe today = allowance − spent today.

## Screenshots

| Dashboard (phone) | Quick add (phone) | Tablet (landscape) |
|---|---|---|
| <img src="docs/screenshots/phase4-phone-dashboard.png" width="200"> | <img src="docs/screenshots/phase4-phone-quick-add.png" width="200"> | <img src="docs/screenshots/phase4-tablet-landscape.png" width="400"> |

| Add expense form | Settings (dark) | Cupertino demo |
|---|---|---|
| <img src="docs/screenshots/phase5-expense-form.png" width="200"> | <img src="docs/screenshots/phase5-settings-dark.png" width="200"> | <img src="docs/screenshots/phase5-cupertino-demo.png" width="200"> |

| History | Expense detail | Categories | Native share sheet |
|---|---|---|---|
| <img src="docs/screenshots/phase6-history.png" width="180"> | <img src="docs/screenshots/phase6-detail.png" width="180"> | <img src="docs/screenshots/phase6-categories.png" width="180"> | <img src="docs/screenshots/phase6-share-sheet.png" width="180"> |

| People | Person page | Settle up (share sheet) |
|---|---|---|
| <img src="docs/screenshots/phase7-people.png" width="200"> | <img src="docs/screenshots/phase7-person.png" width="200"> | <img src="docs/screenshots/phase7-settle-up.png" width="200"> |

| Runtime mic permission | Listening (ripples, live) | Error path |
|---|---|---|
| <img src="docs/screenshots/phase8-mic-permission.png" width="200"> | <img src="docs/screenshots/phase8-listening.png" width="200"> | <img src="docs/screenshots/phase8-no-speech.png" width="200"> |

| Shake → voice capture | Location saved | Reminder notification | Notification permission |
|---|---|---|---|
| <img src="docs/screenshots/phase9-shake-opened-voice.png" width="180"> | <img src="docs/screenshots/phase9-location-saved.png" width="180"> | <img src="docs/screenshots/phase9-reminder-notification.png" width="180"> | <img src="docs/screenshots/phase9-notification-permission.png" width="180"> |

| Offline spending map | Receipt on an expense | Full-screen receipt | "Open in Maps" (geo: intent) |
|---|---|---|---|
| <img src="docs/screenshots/phase10-offline-map.png" width="180"> | <img src="docs/screenshots/phase10-receipt.png" width="180"> | <img src="docs/screenshots/phase10-receipt-viewer.png" width="180"> | <img src="docs/screenshots/phase10-open-in-maps.png" width="180"> |

*(The blocky receipt is the emulator's fake camera picture.)*

| Register (form validation) | Synced + "Shared with you" | Shared expense (read-only) | History |
|---|---|---|---|
| <img src="docs/screenshots/phase11-register.png" width="180"> | <img src="docs/screenshots/phase11-synced.png" width="180"> | <img src="docs/screenshots/phase11-shared-detail.png" width="180"> | <img src="docs/screenshots/phase11-history-shared.png" width="180"> |

| Add widget (launcher dialog) | Widget on the home screen | Light / dark | Mic → voice capture |
|---|---|---|---|
| <img src="docs/screenshots/phase12-add-widget.png" width="180"> | <img src="docs/screenshots/phase12-home-widget.png" width="180"> | <img src="docs/screenshots/phase12-widget-light.png" width="200"><br><img src="docs/screenshots/phase12-widget-dark.png" width="200"> | <img src="docs/screenshots/phase12-mic-opens-voice.png" width="180"> |

| Splash screen | App icon (adaptive) |
|---|---|
| <img src="docs/screenshots/phase14-splash.png" width="180"> | <img src="docs/screenshots/phase14-app-icon.png" width="360"> |

Tablet master–detail History:

<img src="docs/screenshots/phase6-tablet-two-pane.png" width="600">

*(Screenshots are updated as features are added.)*

## Architecture

```mermaid
flowchart LR
  UI[Screens & widgets] --> P[Providers<br/>ChangeNotifier]
  P --> PA[Parser + calculators<br/>pure Dart]
  P --> R[Repositories<br/>interfaces] --> D[DAOs] --> DB[(sqflite)]
  P --> SP[(SharedPreferences)]
  P --> SY[SyncService] --> API[ApiClient http] --> BE[(Django REST API)]
  P --> N[Native services] --> K[Kotlin platform channels]
```

Folder overview: `lib/models`, `lib/data`, `lib/parser`, `lib/services`,
`lib/providers`, `lib/screens`, `lib/widgets`, `lib/utils`, `lib/theme`;
native Android code in `android/app/src/main/kotlin`; API in `backend/`.
Full details in [docs/PHASE0_PLAN.md](docs/PHASE0_PLAN.md).

## Where each syllabus unit and rubric criterion is covered

*(Filled in as each phase is completed.)*

| Syllabus unit | Where in the code |
|---|---|
| 1. Flutter & Dart: project structure, `main.dart`, widget tree, hot reload | `lib/main.dart`, `lib/app.dart`, [docs/SETUP.md](docs/SETUP.md) |
| 2. UI widgets: Stateless/Stateful, Text, Container, Image, Row, Column, Stack, Scaffold, AppBar, assets, padding | `lib/screens/home/home_screen.dart` (`SafeToSpendBanner`), `lib/screens/shell/home_shell.dart`, `lib/widgets/empty_state.dart`, `pubspec.yaml` |
| 3. Navigation & input | **Anonymous route** + result: `openAddExpense` in `lib/screens/expense_form/open_expense_form.dart`; **named route with arguments** + result: `Routes.editExpense` (`lib/routes.dart`, typed `MaterialPageRoute<Expense>`, switch-pattern on arguments); `ExpenseFormScreen`: Form, TextFormField validation, DropdownButtonFormField, RadioGroup, Checkbox, date & time pickers, `PopScope` + "Discard changes?" AlertDialog; `lib/routes.dart` (unknown route); `lib/widgets/budget_dialog.dart` (AlertDialog + Form + TextFormField validation, `Navigator.pop` returns the value); `lib/widgets/quick_add_sheet.dart` (TextEditingController, bottom sheet returns saved expenses); SnackBar with Undo in `lib/screens/home/home_screen.dart` |
| 4. State & lists (Phase 6) | `GridView` (`SliverGrid` with max-extent delegate) in `lib/screens/categories/categories_screen.dart`; History `ListView.builder` with day headers, search (`SearchBar`) and `ChoiceChip` filters, screen-scoped `ChangeNotifierProxyProvider` (`lib/providers/history_controller.dart`); `FutureBuilder` in `expense_detail_screen.dart` and the Categories grid |
| 4. State & lists | `setState` (`HomeShell`, ring toggle in `dashboard_header.dart`); lifting state up (`quick_add_sheet.dart` ↔ `parsed_preview_list.dart`); Provider: `MultiProvider` + `ChangeNotifierProxyProvider` in `lib/app.dart`, `lib/providers/`; `ListView.builder` + `Dismissible` in `home_screen.dart` |
| 5. APIs & JSON | `lib/services/api_client.dart`: `http` GET/POST/PATCH with JSON bodies, token header, pagination (`next` links), timeout, error mapping to a *sealed* `ApiException` hierarchy; JSON → model classes: `SharedSplit.fromJson` (`lib/models/shared_split.dart`), `Expense.fromJson/toJson`, `Person.fromJson/toJson`; async/await + try/catch in `lib/services/sync_service.dart` and `lib/providers/sync_provider.dart`; **FutureBuilder** with loading / error + Retry / data states in `lib/screens/sync/sync_screen.dart` (`SharedWithMeList`); the API itself in `backend/` |
| 6. Local storage & deployment | sqflite CRUD: `lib/data/` (DAOs, repositories, `migrations.dart`); SharedPreferences: `lib/data/settings_store.dart` + `lib/providers/settings_provider.dart` (theme, currency, default budget, shake, reminder, UI style); **app icon** (`android/app/src/main/res/mipmap-anydpi-v26/ic_launcher.xml`), **splash screen** (`res/values-v31/styles.xml`, `res/drawable/launch_background.xml`), **release build** signed with an upload key (`android/app/build.gradle.kts`, [docs/RELEASE.md](docs/RELEASE.md): App Bundle, versioning, Play Console listing, content rating, data safety, testing tracks) |
| 2. Material vs Cupertino | `lib/screens/style_demo/style_demo_screen.dart` (same form built with both widget families) |
| Dart classes, operators, enums | `lib/models/money.dart` (operator overloading, value equality), `lib/models/payment_method.dart` (enhanced enum), `lib/data/data_exceptions.dart` (sealed class) |

| Rubric criterion | Evidence |
|---|---|
| Version control & testing | feature branches merged into `main`; **CI on every push** ([.github/workflows/ci.yml](.github/workflows/ci.yml): analyzer + all tests, fails below 90 % coverage); 382 Flutter unit/widget tests (**95.5 %** line coverage) + 5 on-device integration tests (add → History → delete → Undo, persistence after restart, real Kotlin channels) + 35 Django `APITestCase` tests – see **[docs/TESTING.md](docs/TESTING.md)**; incl. home-widget text/colour rules, widget channel and de-duplicating updater tests, `ApiClient` tests with `MockClient` (every error type, pagination, timeout), sync tests against real SQLite and a fake server (push order, offline keeps the queue, refused change, last-write-wins, shared split → "I owe"), a v1 → v2 migration test, sync-screen widget tests (validation, server errors, FutureBuilder Retry), map projection maths and tap hit-testing, receipt add/replace/remove/orphan clean-up with a fake photo service, photo storage on real temp files, map channel tests, shake-detection rules, sensor/location/reminder channel tests, lifecycle (sensor off in background) and Kotlin → Dart launch-action tests, incl. EventChannel/MethodChannel tests with mocked native side, voice state-machine and capture-sheet tests with a fake recogniser, incl. balance, settle-up message and people-screen tests, incl. platform-channel tests with a mocked native side, master–detail and Hero tests, incl. form, settings and navigation-result tests, incl. 57 table-driven parser tests, dashboard widget tests (swipe-delete + Undo, budget dialog validation, quick add), provider tests with fakes, calendar-edge tests (leap years, month ends, over budget) and a *contract test suite* run against both the SQLite repository and an in-memory fake; on-device `integration_test/database_test.dart` |
| Layout & design | Android **home-screen widget** with its own layout, rounded card, progress bar and light/dark colour resources (`android/app/src/main/res/layout/widget_safe_to_spend.xml`); tablet **master–detail** History (`history_screen.dart`), `Hero` transition list → detail, grid that adds columns on wide screens, `TweenAnimationBuilder` category bars; responsive `NavigationBar` ↔ `NavigationRail`, dashboard switches to two columns on tablets/landscape; `CustomPainter` ring (`lib/widgets/safe_to_spend_ring.dart`) with an explicit `AnimationController` + implicit `AnimatedSwitcher`; Material 3 theme, light/dark, custom font, semantics labels |
| Data persistence (Phase 7) | many-to-many `expense_split` drives People balances: `lib/providers/people_provider.dart` joins person → splits → expenses; settle flags written per split |
| Data persistence | relational SQLite schema (`lib/data/migrations.dart`): many-to-many `expense_split`, FK `RESTRICT`/`CASCADE`/`SET NULL`, CHECK constraints, indices, versioned migrations (v1 → v2 adds `shared_from`), transactions, sync queue. **Shared between users via our own API**: Django models with owner scope and unique `(owner, client_uuid)`, contacts linked to users, splits shared with the linked user (`backend/api/`); offline-first sync with idempotent upserts and last-write-wins (`lib/services/sync_service.dart`, `lib/data/repositories/sqlite_sync_repository.dart`) |
| Programming | Effective Dart lints (`analysis_options.yaml`), every public member documented; repository pattern behind abstract interfaces, dependency injection (`Clock`, `DatabaseFactory`), integer `Money` value type with operator overloading, hand-written UUID v4; rule-based NLP parser with regular expressions incl. look-ahead/look-behind (`lib/parser/`); Dart 3 records and destructuring (`lib/utils/split_calculator.dart`); **Kotlin platform channel** `MethodChannel` ↔ `android/app/src/main/kotlin/.../channels/ShareChannel.kt` (`lib/services/share_service.dart`); switch expressions with type patterns for route arguments (`lib/routes.dart`) |
| Hardware & sensors | **Home-screen widget** (Phase 12): native `AppWidgetProvider` (`widget/SafeToSpendWidget.kt`), `WidgetChannel.kt`, pin request through `AppWidgetManager`; **Microphone** (native speech recognition, loudness animation, runtime permission) – Phase 8; **vibration** (haptic feedback); **accelerometer** shake-to-log (`AccelerometerChannel.kt`, `lib/utils/shake_detector.dart`, `lib/widgets/app_triggers.dart`); **GPS / network location** (`LocationChannel.kt`, `lib/utils/location_capture.dart`); **alarms + notifications** (`reminder/Reminders.kt`) – Phase 9; **camera** receipt photos (`lib/services/photo_service.dart`, `lib/widgets/receipt_section.dart`) and **maps** (`lib/screens/map/map_screen.dart`, `lib/widgets/offline_map.dart`, `AppChannel.kt` → `geo:` intent) – Phase 10. All sensors behind runtime permissions requested only when the user turns the feature on |

## Packages

| Package | Why |
|---|---|
| `material_ui` | Official Material Design widgets. Since Flutter 3.47 they moved out of the SDK; `package:flutter/material.dart` (used in many tutorials) is deprecated but has the **same API**. |
| `cupertino_icons` | iOS-style icons for the Material vs Cupertino demo screen. |
| `sqflite` | Local SQLite database for all relational data (syllabus unit 6). |
| `path` | Builds the database file path safely on any platform. |
| `meta` | `@immutable` annotation for model classes. |
| `provider` | State management with `ChangeNotifier` (syllabus unit 4). |
| `intl` | Money (`Rs 1,00,000`) and time (`3:21 PM`) formatting. |
| `shared_preferences` | Saves settings on the phone (syllabus unit 6), via `SharedPreferencesWithCache`. |
| `cupertino_ui` | Official iOS-style widgets for the Material vs Cupertino demo (moved out of the SDK in Flutter 3.47, like `material_ui`). |
| `shared_preferences_platform_interface` (dev) | Official in-memory SharedPreferences for tests. |
| `flutter_lints` (dev) | Effective Dart lint rules. |
| `flutter_test` (dev, SDK) | Unit and widget tests. |
| `integration_test` (dev, SDK) | Tests that run on a real phone/emulator. |
| `image_picker` | Official flutter.dev plugin: opens Android's camera app (or the photo picker) for receipt photos. The camera app takes the picture, so no CAMERA permission is needed. |
| `path_provider` | Official flutter.dev plugin: the app's private documents folder, where receipt photos are kept. |
| `google_maps_flutter` | Official flutter.dev plugin: the Google map on the Map tab. Only used when a Maps API key is configured (see *Google Maps key* below); without a key the app uses its own offline map. |
| `http` | Official dart.dev package (syllabus unit 5): requests to our Django API. Tests use its `MockClient`. |
| `sqflite_common_ffi` (dev) | Runs real SQLite on the laptop so database tests run with `flutter test` (test-only; approved). |

More packages are added (and justified here) only when a phase needs them.

## Getting started

Full environment setup (Flutter, Android SDK, emulators, phone): [docs/SETUP.md](docs/SETUP.md).

```powershell
flutter pub get
flutter analyze
flutter test --coverage
dart run tool/coverage_summary.dart        # coverage report
flutter test integration_test -d emulator-5554   # on a device
flutter run            # on a connected phone or a running emulator
```

### Backend (optional – the app works offline)

```powershell
cd backend
py -3 -m venv .venv
.venv\Scripts\python.exe -m pip install -r requirements.txt
.venv\Scripts\python.exe manage.py migrate
.venv\Scripts\python.exe manage.py runserver 0.0.0.0:8000
```

Then in the app: *Settings → Account & sync* → server `http://10.0.2.2:8000`
(emulator) or `http://<laptop IP>:8000` (phone on the same Wi-Fi) → Register.
Details, endpoints and tests: [backend/README.md](backend/README.md).

### Google Maps key (optional)

The app works without one (offline map + "Open in Maps"). To see the real
Google map, put your own key in `android/local.properties`, which git ignores,
so the key is never committed:

```properties
MAPS_API_KEY=your-key-here
```

`android/app/build.gradle.kts` reads it into the manifest placeholder
`${MAPS_API_KEY}`; `AppChannel.kt` (`hasMapsKey`) tells Dart whether a key is
present, and the Map tab picks Google Maps or the offline map. Get a key
(Maps SDK for Android) at https://developers.google.com/maps/documentation/android-sdk/get-api-key.

## Documentation

| Document | Contents |
|---|---|
| [docs/SETUP.md](docs/SETUP.md) | installing Flutter, Android SDK, emulators, phone |
| [docs/PHASE0_PLAN.md](docs/PHASE0_PLAN.md) | structure, database schema, routes, phase plan |
| [docs/TESTING.md](docs/TESTING.md) | what every test proves, how to run, coverage, manual checklist |
| [docs/RELEASE.md](docs/RELEASE.md) | signed release, versioning, Google Play |
| [docs/PRIVACY.md](docs/PRIVACY.md) | privacy policy |
| [docs/VIDEO_SCRIPT.md](docs/VIDEO_SCRIPT.md) | 9-minute video plan with timestamps |
| [backend/README.md](backend/README.md) | the Django REST API |

## Licence & credits

See [ATTRIBUTION.md](ATTRIBUTION.md).
