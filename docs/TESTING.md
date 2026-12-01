# Testing VoiceLedger

| Kind | Where | How many | Runs on |
|---|---|---|---|
| Unit + widget tests (Flutter) | `test/` | **382** | the laptop (`flutter test`), and GitHub Actions on every push |
| Integration tests (whole app) | `integration_test/` | **5** | a phone or emulator |
| API tests (Django `APITestCase`) | `backend/api/tests/` | **35** | the laptop, and GitHub Actions |
| Manual checks on devices | [checklist below](#manual-device-checklist) | – | phone + tablet emulator |

Line coverage of `lib/`: **95.5 %** (4446 of 4654 lines).

## How to run

```powershell
# Analyzer (Effective Dart lints) – must print "No issues found!"
flutter analyze

# All unit + widget tests, with coverage
flutter test --coverage

# Readable coverage report (total, per folder, least-covered files);
# --min makes it fail below a percentage, as CI does
dart run tool/coverage_summary.dart --min 90

# Integration tests on a running emulator or a connected phone
flutter devices
flutter test integration_test -d emulator-5554

# API tests
cd backend
.venv\Scripts\python.exe manage.py test api
```

**Continuous integration**: [.github/workflows/ci.yml](../.github/workflows/ci.yml)
runs the analyzer, the Flutter tests (failing below 90 % coverage) and the API
tests on every push and pull request. The result shows as a green tick or red
cross next to each commit on GitHub.

## How the tests are built

* **Test pyramid**: many fast *unit* tests of pure Dart logic (parser,
  calculators, models), fewer *widget* tests of screens, a handful of
  *integration* tests of complete user journeys on a real device.
* **Dependency injection makes the app testable.** Everything that talks to
  the outside world sits behind an interface, and tests pass a fake:
  * repositories → `test/fakes/fake_repositories.dart` (in-memory), or the
    real SQLite engine on the laptop through `sqflite_common_ffi`;
  * Kotlin services (speech, sensors, location, reminders, camera, maps,
    widget) → `test/fakes/fake_services.dart`;
  * the HTTP server → `MockClient` from the `http` package, plus
    `test/fakes/fake_api_server.dart`, a tiny in-memory copy of our API;
  * time → a fixed `Clock` (`testNow` = 30 Nov 2026), so "today" and month
    ends never depend on the day the tests run.
* **Platform channels** are tested from the Dart side with mocked native
  handlers (`TestDefaultBinaryMessenger`): the tests check the exact method
  names and arguments Kotlin receives, and how native errors arrive in Dart.
* **Contract tests**: `test/data/expense_repository_contract.dart` is one
  set of tests run against *both* the SQLite repository and the fake, which
  proves the fake behaves like the real thing.

## What each test proves

### Pure logic (unit tests)

| File | Proves |
|---|---|
| `parser/expense_parser_test.dart` | 57 table-driven sentences: amounts with/without commas, "rs 300", "300 rupees", several items with "and"/commas, category keywords, "split with X and Y", "paid by X", "every month", tricky and invalid sentences |
| `utils/budget_calculator_test.dart` | safe-to-spend: month ends, leap years, last day of the month, over budget, spending today |
| `utils/split_calculator_test.dart` | equal shares (paisa never rounded against others), balances ("owes you" / "you owe"), settled and deleted ignored |
| `utils/shake_detector_test.dart` | threshold, two jolts needed, cooldown |
| `utils/map_projection_test.dart` | lat/lng → pixels (north up, east right, real distances), tap hit-testing, grid and scale bar |
| `utils/date_and_id_test.dart`, `day_grouping_test.dart`, `breakpoints_test.dart` | date keys and day boundaries, UUID v4 format, History grouping, phone/tablet size classes |
| `models/money_test.dart`, `model_mapping_test.dart`, `value_objects_test.dart` | integer money and operators; map ↔ database row and JSON ↔ model for every class; equality/hashCode/copyWith contracts |

### Data (SQLite on the laptop)

| File | Proves |
|---|---|
| `data/database_test.dart` | schema and version, foreign keys (RESTRICT / CASCADE / SET NULL), CHECK constraints, transactions roll back completely, the sync queue is written in the same transaction, data survives re-opening the file |
| `data/expense_repository_test.dart` (+ `_contract.dart`) | the same behaviour from the SQLite repository and the in-memory fake |
| `data/sync_repository_test.dart` | every branch of merging server data: contacts inserted/updated/unchanged, deleted rows, unknown contacts, shared expenses never overwritten |
| `data/settings_store_test.dart` | settings saved through SharedPreferences |

### State (providers)

| File | Proves |
|---|---|
| `providers/*_test.dart` | expense list/totals/undo, budget, people balances, History search and filters, settings persistence, the voice state machine (listening → results → errors) |

### Services and the API client

| File | Proves |
|---|---|
| `services/api_client_test.dart` | requests (method, URL, JSON body, token header), pagination via `next` links, `updated_since`, and every error: 400 field messages, 401, 404, 500, non-JSON, no connection, timeout |
| `services/sync_service_test.dart` | offline-first sync on real SQLite: contact sent before the expense that uses it, an expense changed 3× offline sent once, offline keeps the queue, a refused change does not block others, last write wins, a shared split becomes "I owe aarav Rs 425", settling sends PATCH, v1 → v2 migration keeps data |
| `services/home_widget_test.dart` | home-screen widget texts and colours (ok / 75 % / over / no budget), the widget channel, sending only when something changed |
| `services/*channel*`, `speech_service_test.dart`, `share_service_test.dart`, `photo_and_map_service_test.dart` | the Dart side of every Kotlin channel; receipt photos copied into private storage (real temp files) |

### Screens (widget tests)

| File | Proves |
|---|---|
| `screens/home_screen_test.dart` | dashboard ring, budget dialog validation, swipe-to-delete + Undo |
| `screens/expense_form_test.dart` | every validator, all input types, discard dialog, add/edit return results with `Navigator.pop` |
| `screens/history_screen_test.dart` | grouping, search, chips, long-press menu, detail with Hero, tablet master–detail |
| `screens/people_screen_test.dart` | balances, settle up, person page, add/edit/delete |
| `screens/capture_sheet_test.dart` | voice capture with a fake recogniser: live text, edit, save, errors |
| `screens/map_screen_test.dart`, `receipt_test.dart` | offline map, month toggle, tap a dot, "Open in Maps"; add/replace/remove receipts with no leftover files |
| `screens/sync_screen_test.dart` | login/register validation, server errors shown, FutureBuilder loading/error/Retry, shared expenses read-only |
| `screens/settings_screen_test.dart`, `widgets/*_test.dart`, `app_test.dart`, `routes_test.dart` | theme switching, permissions asked only when needed, shake/notification triggers, unknown routes never crash |

### Integration tests (on a device)

| File | Proves |
|---|---|
| `integration_test/app_flow_test.dart` | **add with the form → appears in History → delete → Undo** with real SQLite; a split shows "owes you" on People; data survives closing and reopening the app; the real Kotlin channels answer |
| `integration_test/database_test.dart` | CRUD with foreign keys on Android's own SQLite |

### API (Django)

| File | Proves |
|---|---|
| `backend/api/tests/test_auth.py` | register (password rules, duplicates), login by username or e-mail, contacts linked when a user registers, token required |
| `backend/api/tests/test_expenses.py` | owner scope (others → 404), upsert by `client_uuid`, last write wins, `updated_since`, validation, splits, soft delete, pagination |
| `backend/api/tests/test_people_splits.py` | linking contacts by e-mail/phone (never to yourself), splits visible only to the linked user, PATCH settled permissions, deleted expenses |

## What automated tests cannot cover

These need real hardware or outside services. They were checked by hand
(screenshots in `docs/screenshots/`) and are listed honestly:

| Area | Why it is not automated | Coverage |
|---|---|---|
| Real speech recognition | needs a microphone and Google's recogniser; the system permission dialog cannot be tapped by tests | logic tested with a fake recogniser |
| Camera | the camera app is another app | file handling tested with real files |
| Google Maps branch | needs a Maps API key (`map_screen.dart` 75 %) | offline map fully tested |
| Home-screen widget on the launcher | drawn by the launcher | texts/colours and channel tested; checked on the emulator |
| Phone ↔ laptop sync over Wi-Fi | needs both devices and the firewall open | sync tested with a fake server and on the emulator against the real server |

## Manual device checklist

Before a release, on the phone **and** the tablet emulator (portrait and
landscape), light and dark theme:

- [ ] Voice: "Paid 850 for lunch, split with Aarav" → card shows Rs 850, Food, split with Aarav → Save → Undo works
- [ ] Shake the phone → voice capture opens (Settings → Shake to log on)
- [ ] Location on → new expense appears on the Map tab → Open in Maps
- [ ] Receipt: take a photo, view full screen, replace, remove
- [ ] Daily reminder: test notification → tap → voice capture
- [ ] Widget: add from Settings, numbers match the dashboard, mic opens voice capture
- [ ] Sync: register, sync, second user shares a split → appears as "You owe"; airplane mode → app keeps working, sync later
- [ ] Tablet landscape: History and People show master–detail
