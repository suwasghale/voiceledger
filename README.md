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
| Offline | often needs internet | 100 % offline-first, syncs later |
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
| Receipt photo (camera), spending map | 10 | 🔜 |
| Sync & sharing with our own Django REST API | 11 | 🔜 |
| Android home-screen widget | 12 | 🔜 |
| App icon, splash screen, release build | 14 | 🔜 |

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
| 5. APIs & JSON | Phase 11 |
| 6. Local storage & deployment | sqflite CRUD: `lib/data/` (DAOs, repositories, `migrations.dart`); SharedPreferences: `lib/data/settings_store.dart` + `lib/providers/settings_provider.dart` (theme, currency, default budget, shake, reminder, UI style); release in Phase 14 |
| 2. Material vs Cupertino | `lib/screens/style_demo/style_demo_screen.dart` (same form built with both widget families) |
| Dart classes, operators, enums | `lib/models/money.dart` (operator overloading, value equality), `lib/models/payment_method.dart` (enhanced enum), `lib/data/data_exceptions.dart` (sealed class) |

| Rubric criterion | Evidence |
|---|---|
| Version control & testing | feature branches merged into `main`; 285 unit/widget tests (95 % line coverage) incl. shake-detection rules, sensor/location/reminder channel tests, lifecycle (sensor off in background) and Kotlin → Dart launch-action tests, incl. EventChannel/MethodChannel tests with mocked native side, voice state-machine and capture-sheet tests with a fake recogniser, incl. balance, settle-up message and people-screen tests, incl. platform-channel tests with a mocked native side, master–detail and Hero tests, incl. form, settings and navigation-result tests, incl. 57 table-driven parser tests, dashboard widget tests (swipe-delete + Undo, budget dialog validation, quick add), provider tests with fakes, calendar-edge tests (leap years, month ends, over budget) and a *contract test suite* run against both the SQLite repository and an in-memory fake; on-device `integration_test/database_test.dart` |
| Layout & design | tablet **master–detail** History (`history_screen.dart`), `Hero` transition list → detail, grid that adds columns on wide screens, `TweenAnimationBuilder` category bars; responsive `NavigationBar` ↔ `NavigationRail`, dashboard switches to two columns on tablets/landscape; `CustomPainter` ring (`lib/widgets/safe_to_spend_ring.dart`) with an explicit `AnimationController` + implicit `AnimatedSwitcher`; Material 3 theme, light/dark, custom font, semantics labels |
| Data persistence (Phase 7) | many-to-many `expense_split` drives People balances: `lib/providers/people_provider.dart` joins person → splits → expenses; settle flags written per split |
| Data persistence | relational SQLite schema (`lib/data/migrations.dart`): many-to-many `expense_split`, FK `RESTRICT`/`CASCADE`/`SET NULL`, CHECK constraints, indices, versioned migrations, transactions, sync queue. Sharing via API in Phase 11 |
| Programming | Effective Dart lints (`analysis_options.yaml`), every public member documented; repository pattern behind abstract interfaces, dependency injection (`Clock`, `DatabaseFactory`), integer `Money` value type with operator overloading, hand-written UUID v4; rule-based NLP parser with regular expressions incl. look-ahead/look-behind (`lib/parser/`); Dart 3 records and destructuring (`lib/utils/split_calculator.dart`); **Kotlin platform channel** `MethodChannel` ↔ `android/app/src/main/kotlin/.../channels/ShareChannel.kt` (`lib/services/share_service.dart`); switch expressions with type patterns for route arguments (`lib/routes.dart`) |
| Hardware & sensors | **Microphone** (native speech recognition, loudness animation, runtime permission) – Phase 8; **vibration** (haptic feedback); **accelerometer** shake-to-log (`AccelerometerChannel.kt`, `lib/utils/shake_detector.dart`, `lib/widgets/app_triggers.dart`); **GPS / network location** (`LocationChannel.kt`, `lib/utils/location_capture.dart`); **alarms + notifications** (`reminder/Reminders.kt`) – Phase 9; camera in Phase 10. All sensors behind runtime permissions requested only when the user turns the feature on |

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
| `sqflite_common_ffi` (dev) | Runs real SQLite on the laptop so database tests run with `flutter test` (test-only; approved). |

More packages are added (and justified here) only when a phase needs them.

## Getting started

Full environment setup (Flutter, Android SDK, emulators, phone): [docs/SETUP.md](docs/SETUP.md).

```powershell
flutter pub get
flutter analyze
flutter test
flutter run            # on a connected phone or a running emulator
```

## Licence & credits

See [ATTRIBUTION.md](ATTRIBUTION.md).
