# VoiceLedger – Phase 0 Plan (for approval)

Status: **approved on 30 Nov 2026** (all decisions D1–D8 accepted).

Changes made during Phase 1:
- Font **Poppins** instead of Inter (Google Fonts only ships Inter as one variable font; Poppins has a separate file per weight).
- Flutter 3.47+ moved Material widgets to the official **`material_ui`** package (and Cupertino to **`cupertino_ui`**). `package:flutter/material.dart` is deprecated, so we import `package:material_ui/material_ui.dart` – same API.
- Theme lives in `lib/theme/app_theme.dart`.

Changes made during Phase 2:
- `sync_queue.entity` is `expense | person` (an expense's splits travel with the expense, so there is no separate `split` entity).
- New `ExpenseDraft` model: what the form/parser hands to the repository before an expense has an id, UUID and timestamps.
- Person deletions are local only (allowed only when the person has no splits), so they are not queued for sync.
- Dates are stored as fixed-length ISO-8601 UTC text (millisecond precision) so text order = date order in SQL.

Assessment: SQA J6TK 04 *Mobile Application Development* (SCQF 7, LCCI GQ Diploma in Computing & IT).
Target: Android phone **and** tablet, portrait **and** landscape. iOS not required.

Open this file in VS Code with **Markdown Preview Enhanced** (`Ctrl+K V`) to see the diagrams.

---

## 0. Decisions you need to approve

| # | Decision | Recommendation |
|---|---|---|
| D1 | Backend base | Write a **small Django 5.2 LTS + DRF backend from scratch** in `/backend`, *not* from `sg-fullstack-starter`. The starter is a production web stack (Django 6, Celery, Redis, Postgres, JWT, Docker); the brief asks for Django 5 + `rest_framework.authtoken`, and you must explain every line in the video. |
| D2 | Android package name | `com.suwasghale.voiceledger` (also used for the Maps key restriction). |
| D3 | Minimum Android version | **minSdk 26 (Android 8.0)** = your Galaxy A5. Gives native adaptive icons and notification channels with no extra code. |
| D4 | Third-party packages | Only **one** non-official package requested: `sqflite_common_ffi` (dev/test only). Everything else is syllabus/official packages or **our own Kotlin platform channels** (see §5). |
| D5 | Schema additions | A few columns beyond your brief (marked ➕ in §2), needed for sync, the form and shared splits. |
| D6 | Google Maps | Map is built in a late phase and is **optional**: if there is no key, the map screen shows a friendly fallback. You decide later about the billing account. |
| D7 | Where the API runs | Locally on the laptop (`10.0.2.2:8000` from the emulator, laptop LAN IP from the phone). Optional free hosting later so the assessor can try it. |
| D8 | Auth token storage | Stored in `SharedPreferences` (syllabus package). Documented as a known trade-off (a production app would use the Android Keystore). |

---

## a) Project structure

One Git repository. The Flutter app is at the root (so `flutter run` works from the root); the Django API lives in `/backend`.

```text
voiceledger/
├── android/app/src/main/
│   ├── AndroidManifest.xml            permissions, widget receiver, deep link for voice capture
│   ├── kotlin/com/suwasghale/voiceledger/
│   │   ├── MainActivity.kt            registers all platform channels
│   │   ├── channels/
│   │   │   ├── SpeechChannel.kt       SpeechRecognizer → MethodChannel + EventChannel (partial results)
│   │   │   ├── ShakeChannel.kt        accelerometer SensorManager → EventChannel
│   │   │   ├── LocationChannel.kt     LocationManager (GPS/network) → MethodChannel
│   │   │   ├── ShareChannel.kt        Intent.ACTION_SEND (settle-up message)
│   │   │   ├── ReminderChannel.kt     AlarmManager daily reminder + NotificationChannel
│   │   │   ├── HapticsChannel.kt      (only if Flutter's HapticFeedback is not enough)
│   │   │   └── PermissionHelper.kt    runtime permission requests (mic, camera, location, notifications)
│   │   ├── widget/SafeToSpendWidget.kt   AppWidgetProvider (home-screen widget)
│   │   └── reminder/ReminderReceiver.kt  BroadcastReceiver that shows the notification
│   └── res/  layout/widget_safe_to_spend.xml, xml/safe_to_spend_widget_info.xml,
│             drawable/ic_launcher_foreground.xml (vector icon), values/styles.xml (splash)
├── assets/
│   ├── fonts/        Inter (OFL licence) – custom font via pubspec.yaml
│   └── images/       empty-state illustrations, onboarding image
├── lib/
│   ├── main.dart                     entry point: DB init → MultiProvider → VoiceLedgerApp
│   ├── app.dart                      MaterialApp: light/dark theme, routes, onGenerateRoute
│   ├── routes.dart                   all route names + argument classes in ONE file
│   ├── models/                       plain Dart classes with fromMap/toMap/fromJson/toJson/copyWith
│   │   ├── money.dart                value class: integer minor units + currency, formatting, arithmetic
│   │   ├── category.dart  person.dart  expense.dart  expense_split.dart  budget.dart
│   │   ├── parsed_expense.dart       output of the parser (before saving)
│   │   ├── payment_method.dart       enum (cash, card, wallet, bank)
│   │   └── sync_operation.dart       one row of sync_queue
│   ├── data/
│   │   ├── database_helper.dart      opens DB, PRAGMA foreign_keys=ON, onCreate/onUpgrade
│   │   ├── migrations.dart           versioned migration scripts (v1, v2, …)
│   │   ├── daos/                     one DAO per table (raw SQL, transactions)
│   │   └── repositories/             abstract interfaces + SQLite implementations
│   │       ├── expense_repository.dart          (abstract)
│   │       └── sqlite_expense_repository.dart   (implements it, writes sync_queue in same transaction)
│   ├── parser/
│   │   ├── expense_parser.dart       public API: List<ParsedExpense> parse(String sentence)
│   │   ├── amount_extractor.dart     "1,200" "rs 300" "300 rupees" "1.5k"
│   │   ├── category_matcher.dart     keyword → category (keywords editable in Settings)
│   │   └── people_extractor.dart     "split with A and B", "paid by X"
│   ├── services/
│   │   ├── api_client.dart           http GET/POST/PUT/DELETE, token header, error mapping
│   │   ├── sync_service.dart         push sync_queue → pull updated_since → merge
│   │   ├── speech_service.dart       Dart side of the speech channel (Stream<SpeechEvent>)
│   │   ├── shake_service.dart        threshold + debounce on accelerometer stream
│   │   ├── location_service.dart     current position at save time (nullable)
│   │   ├── share_service.dart        settle-up share intent
│   │   ├── reminder_service.dart     schedule/cancel daily reminder
│   │   ├── home_widget_service.dart  pushes "safe to spend" to the Android widget
│   │   └── photo_service.dart        image_picker + copy into app documents dir
│   ├── providers/                    ChangeNotifier classes
│   │   ├── expense_provider.dart  budget_provider.dart  people_provider.dart
│   │   ├── settings_provider.dart  (SharedPreferences)
│   │   └── sync_provider.dart      (login state, last sync, errors)
│   ├── screens/
│   │   ├── shell/            HomeShell: NavigationBar on phones, NavigationRail on tablets
│   │   ├── home/             dashboard + today's list
│   │   ├── voice/            voice capture sheet + confirmation sheet
│   │   ├── expense_form/     manual add/edit form
│   │   ├── expense_detail/   detail with receipt photo (Hero)
│   │   ├── history/          grouped list + search + filter (two-pane on tablet)
│   │   ├── categories/       GridView
│   │   ├── people/           list + detail (two-pane on tablet)
│   │   ├── map/              spending map
│   │   ├── settings/         settings + keyword editor
│   │   ├── auth/             login / register
│   │   ├── sync/             sync status (FutureBuilder) + "shared with me"
│   │   └── style_demo/       Material vs Cupertino demo screen
│   ├── widgets/
│   │   ├── safe_to_spend_ring.dart   CustomPainter + AnimationController
│   │   ├── mic_button.dart           pulsing animated mic
│   │   ├── responsive_two_pane.dart  LayoutBuilder master–detail
│   │   └── expense_tile.dart  category_tile.dart  money_text.dart  empty_state.dart
│   └── utils/
│       ├── budget_calculator.dart    safe-to-spend maths (pure, unit-tested)
│       ├── split_calculator.dart     equal splits with remainder + net balances (pure)
│       ├── breakpoints.dart          phone/tablet widths
│       ├── date_utils.dart           days in month, leap years, grouping by day
│       └── id_generator.dart         UUID v4 written by hand with Random.secure()
├── test/                       unit + widget tests (mirrors lib/)
│   ├── parser/  utils/  models/  data/  widgets/  screens/
│   └── fakes/                   FakeExpenseRepository, FakeApiClient …
├── integration_test/           full flows on a device/emulator
├── backend/                    Django 5.2 + DRF (see §2b)
│   ├── manage.py  requirements.txt  README.md  .env.example
│   ├── config/                 settings.py, urls.py
│   └── ledger/                 models, serializers, views, permissions, urls, tests/
├── docs/   SETUP.md  PHASE0_PLAN.md  RELEASE.md  VIDEO_SCRIPT.md
├── README.md  TESTING.md  ATTRIBUTION.md
├── analysis_options.yaml       flutter_lints + a few stricter rules
├── pubspec.yaml
└── .gitignore                  Flutter + Django (build/, .dart_tool/, local.properties, *.keystore,
                                key.properties, .venv/, db.sqlite3, .env, coverage/)
```

**Layers (dependency direction):** `screens/widgets → providers → repositories (abstract) → DAOs → sqflite`,
and `providers → services → platform channels / http`. Screens never touch SQL or HTTP directly.

```mermaid
flowchart LR
  subgraph UI
    S[Screens & widgets]
  end
  subgraph State
    P[Providers<br/>ChangeNotifier]
  end
  subgraph Domain
    PA[Parser<br/>pure Dart]
    C[Calculators<br/>budget, splits]
  end
  subgraph Data
    R[Repository<br/>interfaces]
    D[DAOs]
    DB[(sqflite<br/>voiceledger.db)]
    SP[(SharedPreferences)]
  end
  subgraph Services
    API[ApiClient<br/>http]
    SY[SyncService]
    N[Native services<br/>speech, shake, GPS,<br/>share, reminder, widget]
  end
  K[Kotlin<br/>platform channels]
  BE[(Django REST API)]
  S --> P
  P --> PA
  P --> C
  P --> R
  R --> D --> DB
  P --> SP
  P --> SY --> API --> BE
  SY --> R
  P --> N --> K
```

---

## b) Database schema

### Local SQLite (sqflite) – `PRAGMA foreign_keys = ON`, versioned migrations, transactions

Money is always stored as **integer minor units** (paisa/cents): Rs 850.50 → `85050`. No floating point.
`paid_by_person_id = NULL` means **I** paid. `deleted = 1` is a *soft delete* (needed for Undo and for syncing deletions).

```mermaid
erDiagram
  CATEGORY ||--o{ EXPENSE : "classifies"
  PERSON |o--o{ EXPENSE : "paid by (NULL = me)"
  EXPENSE ||--o{ EXPENSE_SPLIT : "is split into"
  PERSON ||--o{ EXPENSE_SPLIT : "owes a share of"

  CATEGORY {
    int id PK
    text name UK
    int color "ARGB int"
    text icon "Material icon name"
    text keywords "comma separated, editable"
  }
  PERSON {
    int id PK
    text uuid UK "➕ client id for sync"
    text name
    text phone "nullable"
    text email "➕ nullable, links to another app user"
    int remote_id "nullable"
  }
  EXPENSE {
    int id PK
    text uuid UK "➕ client id for idempotent sync"
    int amount_minor "e.g. 85000 = Rs 850.00"
    text currency "NPR"
    text description
    int category_id FK
    int paid_by_person_id FK "nullable = me"
    text payment_method "➕ cash|card|wallet|bank (form Radio)"
    text date_time "ISO-8601"
    real lat "nullable"
    real lng "nullable"
    text photo_path "nullable, file in app documents dir"
    int is_recurring "0/1"
    text shared_from "➕ v2: owner name if shared with me (read-only)"
    text created_at
    text updated_at
    int remote_id "nullable"
    int deleted "0/1 soft delete"
  }
  EXPENSE_SPLIT {
    int expense_id PK, FK
    int person_id PK, FK
    int share_minor
    int settled "0/1"
  }
  BUDGET {
    text month PK "YYYY-MM"
    int amount_minor
  }
  SYNC_QUEUE {
    int id PK
    text entity "expense|person"
    int entity_id
    text op "insert|update|delete"
    text created_at
    int attempts "➕"
    text last_error "➕ nullable"
  }
```

**Foreign-key actions**
- `expense.category_id → category.id` **ON DELETE RESTRICT** (a category in use cannot be deleted).
- `expense.paid_by_person_id → person.id` **ON DELETE SET NULL**.
- `expense_split.expense_id → expense.id` **ON DELETE CASCADE**.
- `expense_split.person_id → person.id` **ON DELETE RESTRICT** (cannot delete someone who still has splits).

**Indices**: `expense(date_time)`, `expense(category_id)`, `expense(deleted, date_time)`,
`expense_split(person_id)`, `sync_queue(created_at)`, unique `expense(uuid)`, unique `person(uuid)`.

**Migrations** (shown honestly in the video, not faked):
- **v1** (feature/db): all tables above except `expense.shared_from`, plus 9 seeded categories with keywords.
- **v2** (feature/sync-api): `ALTER TABLE expense ADD COLUMN shared_from TEXT` – a real upgrade path tested in an integration test (open v1 DB → upgrade → data kept).

**Transactions**: saving an expense with its splits *and* its `sync_queue` row happens in one `db.transaction()`, so a crash can never leave half an expense.

**SharedPreferences (settings, not relational data)**: monthly budget default, currency, shake-to-log on/off, reminder time, theme mode, UI style (Material/Cupertino demo), API base URL, auth token, last sync time.

### Remote (Django) – shared between users

```mermaid
erDiagram
  USER ||--o{ EXPENSE : owns
  USER ||--o{ PERSON : "has contacts"
  USER |o--o{ PERSON : "is linked as"
  EXPENSE ||--o{ SPLIT : has
  PERSON ||--o{ SPLIT : owes

  USER {
    int id PK
    text username
    text email UK
  }
  EXPENSE {
    int id PK
    int owner FK
    uuid client_uuid "unique per owner"
    int amount_minor
    text currency
    text description
    text category
    text payment_method
    datetime date_time
    float lat
    float lng
    bool is_recurring
    bool deleted
    datetime updated_at
  }
  PERSON {
    int id PK
    int owner FK
    uuid client_uuid
    text name
    text email
    text phone
    int linked_user FK "nullable"
  }
  SPLIT {
    int id PK
    int expense FK
    int person FK
    int share_minor
    bool settled
  }
```

"Splits shared with me" = `SPLIT` rows whose `person.linked_user` is the logged-in user.

**Endpoints** (Token auth, owner-scoped, paginated, validated in serializers):

| Method | URL | Purpose |
|---|---|---|
| POST | `/api/register` | create user → token |
| POST | `/api/login` | username/email + password → token |
| GET/POST | `/api/expenses?updated_since=…` | my expenses (paginated) / create (idempotent by `client_uuid`) |
| GET/PUT/PATCH/DELETE | `/api/expenses/{id}` | one of *my* expenses only (others → 404) |
| GET/POST | `/api/people` | my contacts; POST with `email` or `phone` links to an existing user |
| GET | `/api/splits` | splits other users shared with me |
| PATCH | `/api/splits/{id}` | mark settled (only the payer or the linked user) |

**Sync algorithm (offline-first)**: every local change → SQLite + `sync_queue` row (same transaction) → when online,
`SyncService` pushes the queue oldest-first, stores returned `remote_id`s, then pulls `updated_since=lastSync` and merges
(*last-write-wins* on `updated_at`). Failures increase `attempts`, keep the row, and are shown on the Sync screen. The app works 100 % with the server switched off.

---

## c) Screen & route map

All named routes live in `lib/routes.dart`. Arguments are passed with typed argument classes.

```mermaid
flowchart TD
  SPL([Native splash]) --> SHELL
  WID([Home-screen widget<br/>mic button]) -- "deep link<br/>voiceledger://voice" --> VOICE
  SHAKE([Shake gesture]) --> VOICE

  subgraph SHELL["/  HomeShell – NavigationBar (phone) / NavigationRail (tablet)"]
    HOME[Home dashboard<br/>SafeToSpendRing + today list]
    HIST[History<br/>grouped, search, filter]
    CAT[Categories<br/>GridView]
    PEOP[People<br/>balances]
    MAP[Spending map]
  end

  HOME -- mic tap --> VOICE[Voice capture sheet<br/>live partial text]
  VOICE --> CONF[Confirmation sheet<br/>editable parsed entries]
  CONF -- save --> HOME

  HOME -- "+ (anonymous route<br/>MaterialPageRoute)" --> FORM[/expense/edit<br/>Form/]
  HIST -- "long-press → Edit" --> FORM
  FORM -- "Navigator.pop(expense)" --> HOME

  HOME --> DET[/expense/detail<br/>Hero + receipt photo/]
  HIST --> DET
  CAT -- "pushNamed('/history',<br/>arguments: CategoryFilter)" --> HISTF[/history<br/>filtered/]
  PEOP --> PDET[/people/detail<br/>shared expenses, settle up/]
  PDET -- share intent --> SHARE([Android share sheet])

  HOME -- app bar --> SET[/settings/]
  SET --> KW[/settings/keywords/]
  SET --> DEMO[/style-demo<br/>Material vs Cupertino/]
  SET --> SYNC[/sync<br/>FutureBuilder + shared with me/]
  SYNC --> LOGIN[/login/] --> REG[/register/]
```

| Route | Screen | Arguments → Result |
|---|---|---|
| `/` | HomeShell (5 tabs) | – |
| *(anonymous)* | ExpenseFormScreen (add) | `MaterialPageRoute` → returns `Expense?` |
| `/expense/edit` | ExpenseFormScreen (edit) | `Expense` → returns `Expense?` |
| `/expense/detail` | ExpenseDetailScreen | `int expenseId` |
| `/history` | HistoryScreen (filtered) | `CategoryFilter` |
| `/people/detail` | PersonDetailScreen | `int personId` |
| `/voice` | VoiceCaptureScreen (from widget/deep link) | – → returns `List<Expense>` |
| `/settings`, `/settings/keywords` | Settings | – |
| `/style-demo` | Material vs Cupertino | – |
| `/sync`, `/login`, `/register` | Sync & auth | login returns `bool` |

**Tablet / landscape**: width ≥ 600 dp → `NavigationRail` instead of bottom bar; History and People become
**two-pane master–detail** (list left, detail right, no navigation push). Breakpoints in `utils/breakpoints.dart`.

---

## d) Phase plan

Each phase = one feature branch, merged into `main` when its tests and `flutter analyze` pass. **You make the
commits.** Within each phase I will suggest **2–4 commit points** (not one big commit), and you should spread the
phases over several days, because the rubric rewards *regular commits over an extended period*.

Legend – syllabus units: **U1** Flutter & Dart · **U2** UI widgets · **U3** Navigation & input · **U4** State & lists ·
**U5** APIs & JSON · **U6** Local storage & deployment. Rubric: **VC** version control & testing · **LD** layout & design ·
**DP** data persistence · **PR** programming · **HW** hardware & sensors.

| # | Branch | What gets built | Syllabus | Rubric |
|---|---|---|---|---|
| 1 | `feature/setup` | `flutter create`, folders, `analysis_options.yaml` (flutter_lints), theme (light/dark), Inter font + images in `pubspec.yaml`, `routes.dart` skeleton, placeholder screens, HomeShell with responsive nav, `.gitignore`, README skeleton, **first push to GitHub** | U1, U2 | VC, LD |
| 2 | `feature/db` | models (to/fromMap, to/fromJson), `Money`, DatabaseHelper, migration v1 + seed, DAOs, repositories behind interfaces, transactions; unit tests with `sqflite_common_ffi` + fake repository | U1, U6 | DP, PR, VC |
| 3 | `feature/parser` | rule-based parser (amounts, multiple items, categories, split with/paid by, recurring), `BudgetCalculator`, `SplitCalculator`; **30+ parser tests**, month-edge/leap-year/over-budget tests | U1 | PR, VC |
| 4 | `feature/ui-home` | Providers + `MultiProvider`, dashboard, **SafeToSpendRing CustomPainter** with animation, today's `ListView.builder`, `Dismissible` + Undo `SnackBar`, lifting state up | U2, U4 | LD, PR |
| 5 | `feature/forms-navigation` | manual form (validation, `DropdownButtonFormField`, `Radio`, `Checkbox`, date picker), push/pop **with result**, named + anonymous routes, `AlertDialog`, Settings with **SharedPreferences**, theme switch, Material vs Cupertino demo | U2, U3, U6 | LD, PR |
| 6 | `feature/history-grid` | History grouped by day, search + category filter, long-press menu, Categories `GridView`, named route with arguments, **two-pane tablet layout**, Hero transition, `AnimatedList` | U3, U4 | LD |
| 7 | `feature/people-splits` | People list with net balances, person detail, settle up, **ShareChannel** (Kotlin `ACTION_SEND`) | U4 | DP, PR |
| 8 | `feature/voice-native` | **Kotlin SpeechRecognizer** via MethodChannel + EventChannel (partial results), runtime mic permission, pulsing mic, confirmation sheet, haptic feedback, Undo | U1, U4 | PR (advanced), HW |
| 9 | `feature/sensors` | **Shake-to-log** (accelerometer EventChannel, threshold + debounce), **GPS location** at save time, daily reminder (AlarmManager + notification) | – | HW, PR |
| 10 | `feature/map-camera` | **Camera** receipt photo (`image_picker`), stored with `path_provider`, thumbnail; spending map (`google_maps_flutter`, coloured markers) – optional if no key | U6 | HW, DP |
| 11 | `feature/sync-api` | Django backend + APITestCase tests; `ApiClient`, login/register, `SyncService`, migration **v2**, `FutureBuilder` loading/error states, "shared with me" | U5 | DP, PR |
| 12 | `feature/widget` | Android **home-screen widget** (AppWidgetProvider) showing safe-to-spend + mic button deep link | – | PR, HW |
| 13 | `feature/tests` | remaining widget tests, **integration_test** flows, `flutter test --coverage`, **TESTING.md** | – | VC |
| 14 | `feature/release` | app icon (adaptive vector), splash screen, release APK/AAB build, README, RELEASE.md, VIDEO_SCRIPT.md, ATTRIBUTION.md | U6 | VC, LD |

Tests are written **inside** every phase (phase 13 only fills the gaps and adds integration tests).
At the end of each phase I will: run `flutter analyze` + tests, explain the phase in simple terms, give you the exact
git commands, then **stop and wait**.

### Coverage check – every syllabus item has a home

| Syllabus item | Where |
|---|---|
| Project structure, `main.dart`, widget tree, CLI, hot reload | P1 (`main.dart`, `app.dart`), SETUP.md |
| Dart variables/types/operators/functions/classes | P2 models, `Money` (operator overloading), P3 parser |
| Stateless vs Stateful, Text/Container/Image/Row/Column/Stack/Scaffold/AppBar | P1, P4 (ring uses `Stack`), P6 |
| Material vs Cupertino | P5 style demo screen |
| pubspec assets: fonts, images | P1 |
| Padding/margin/alignment | everywhere, explained on dashboard |
| Named + anonymous routes, push/pop with data | P5, P6 |
| Form, TextFormField, controller, validation, AlertDialog, SnackBar | P5, P4 (Undo) |
| setState, lifting state up, Provider | P4, P5 |
| ListView, ListView.builder, GridView, toggling UI | P4, P6 |
| http GET/POST, JSON → models, async/await, errors, FutureBuilder | P11 |
| sqflite CRUD, SharedPreferences | P2, P5 |
| App icon, splash, release APK, Play Store overview | P14, RELEASE.md |

### Rubric – how we aim for the top band

- **VC**: 14 feature branches merged into `main`, several commits per branch over weeks, unit + widget + integration + backend tests, coverage report.
- **LD**: 30+ widget types, phone + tablet, portrait + landscape (NavigationRail, two-pane), CustomPainter ring, explicit + implicit animations, Hero, AnimatedList, dark mode, semantics labels.
- **DP**: 6-table relational schema with FKs, many-to-many splits, migrations, transactions, plus multi-user sharing through our own REST API.
- **PR**: layered architecture with interfaces, Effective Dart + lints, dartdoc on every public member. Advanced techniques beyond the course: **Kotlin platform channels** (speech, sensors, share, widget, alarms), a hand-written NLP parser, an offline-first sync queue, a UUID generator, and the `Money` value type.
- **HW**: microphone (speech), accelerometer (shake), GPS (location), camera (receipt), vibration (haptics), and a home-screen widget.

---

## e) Package list

### Flutter (`pubspec.yaml`)

| Package | Publisher | Why | Status |
|---|---|---|---|
| `provider` | syllabus | state management (ChangeNotifier) | allowed |
| `sqflite` | syllabus | local relational DB | allowed |
| `shared_preferences` | flutter.dev | settings, token | allowed |
| `http` | dart.dev | REST API calls | allowed |
| `path` | dart.dev | build DB/file paths | allowed |
| `path_provider` | flutter.dev | app documents dir for receipt photos | allowed |
| `image_picker` | flutter.dev | take receipt photo with camera | allowed |
| `google_maps_flutter` | flutter.dev | spending map | allowed (needs key) |
| `intl` | dart.dev | currency + date formatting | allowed |
| `flutter_lints` (dev) | flutter.dev | Effective Dart lint rules | allowed |
| `integration_test` (dev, SDK) | flutter.dev | end-to-end tests on device | allowed |
| `flutter_test` (dev, SDK) | flutter.dev | unit + widget tests | allowed |
| **`sqflite_common_ffi`** (dev only) | tekartik.com (sqflite's author) | run DB/DAO/migration tests on the laptop with `flutter test` (no phone needed) | **needs your OK** |

### Written ourselves instead of adding packages

| Would normally use | We write instead |
|---|---|
| `speech_to_text` | `SpeechChannel.kt` (Android SpeechRecognizer) |
| `sensors_plus` | `ShakeChannel.kt` (SensorManager) |
| `geolocator` | `LocationChannel.kt` (LocationManager) |
| `share_plus` | `ShareChannel.kt` (`Intent.ACTION_SEND`) |
| `home_widget` | `SafeToSpendWidget.kt` (AppWidgetProvider) |
| `flutter_local_notifications` | `ReminderChannel.kt` + `ReminderReceiver.kt` |
| `permission_handler` | `PermissionHelper.kt` |
| `uuid` | `utils/id_generator.dart` |
| `flutter_launcher_icons` / `flutter_native_splash` | adaptive vector icon + splash theme XML by hand |
| `connectivity_plus` | try the request, catch `SocketException`, retry later |

### Backend (`backend/requirements.txt`)

| Package | Why |
|---|---|
| `Django>=5.2,<5.3` | web framework (5.2 LTS, supports Python 3.14) |
| `djangorestframework` | REST API, serializers, token auth, pagination |
| `coverage` (dev) | backend test coverage |

---

## Risks and notes

- **Speech recognition** needs the Google app/speech service on the device. Works on your Galaxy A5; on the emulator the mic must be enabled (Extended controls → Microphone). The demo is recorded on the phone.
- **Tablet** testing is emulator-only (no physical tablet). Run one emulator at a time.
- **Maps** needs a billing account; the app is fully usable without it.
- **Phone → laptop API**: phone and laptop on the same Wi-Fi, Django run with `0.0.0.0:8000`, Windows Firewall rule for port 8000 (admin; I will tell you when).
- **Time**: this is a large brief. If time gets short, the order of cutting is: map → widget → reminder. Everything the rubric needs most comes first.
