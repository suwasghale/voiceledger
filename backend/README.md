# VoiceLedger API (Django 5.2 + Django REST Framework)

The small REST API that lets VoiceLedger **back up expenses** and **share
splits between users**. The app is *offline-first*: it works fully without
this server and syncs when it can reach it.

## Run it on the laptop

```powershell
cd backend
py -3 -m venv .venv
.venv\Scripts\python.exe -m pip install -r requirements.txt
.venv\Scripts\python.exe manage.py migrate
.venv\Scripts\python.exe manage.py runserver 0.0.0.0:8000
```

`0.0.0.0` means "answer on every network card", so the emulator and a real
phone can reach it (Windows may ask to allow Python through the firewall –
allow it on **private** networks).

| Where the app runs | Server address to type in *Settings → Account & sync* |
|---|---|
| Android emulator | `http://10.0.2.2:8000` (10.0.2.2 is the emulator's name for the laptop) |
| Real phone on the same Wi-Fi | `http://<laptop IP>:8000`, e.g. `http://192.168.18.91:8000` – also add that IP to `DJANGO_ALLOWED_HOSTS` |

Settings come from environment variables or a git-ignored `backend/.env`
(copy `.env.example`). **Never commit a real `DJANGO_SECRET_KEY`.**

### Demo data for the video

```powershell
.venv\Scripts\python.exe manage.py seed_demo --email you@example.com
```

Creates the user *aarav* who paid Rs 850 for lunch and split it 50/50 with
the contact `you@example.com`. Register in the app with that e-mail and the
lunch appears under "Shared with you", in History and on the People tab.

### Tests

```powershell
.venv\Scripts\python.exe manage.py test api
```

35 `APITestCase` tests cover every endpoint: auth, validation, owner scope
(other users' rows → 404), upsert, last-write-wins, `updated_since`,
pagination, soft delete, linking contacts, shared splits and permissions.

## Data model

```mermaid
erDiagram
  USER ||--o| PROFILE : "has (phone)"
  USER ||--o{ EXPENSE : owns
  USER ||--o{ PERSON : "owns (contacts)"
  USER |o--o{ PERSON : "linked_user"
  EXPENSE ||--o{ SPLIT : "split into"
  PERSON ||--o{ SPLIT : owes
```

* `(owner, client_uuid)` is unique for expenses and people: the phone's own
  id, so sending the same change twice updates instead of duplicating.
* `modified` is set by the server on every save; `?updated_since=` filters
  on it, so a phone with a wrong clock cannot miss changes.
* A contact is **linked** to another user when its e-mail or phone matches
  theirs (also when that user registers later). Splits with a linked
  contact are "shared with" that user.

## Endpoints

All bodies are JSON. Except register/login, every request needs the header
`Authorization: Token <token>`. Lists are paginated
(`{count, next, previous, server_time, results}`, 50 per page,
`?page=2`, `?page_size=`).

| Method | URL | What it does |
|---|---|---|
| POST | `/api/register` | `{username, email, password, phone?}` → `201 {token, username, email}`; password checked by Django's validators |
| POST | `/api/login` | `{login (username or e-mail), password}` → `{token, …}` |
| GET | `/api/me` | who am I + `server_time` |
| GET | `/api/expenses?updated_since=` | my expenses (with `splits`) |
| POST | `/api/expenses` | create, or update the row with the same `client_uuid` (only if the sent `updated_at` is newer: *last write wins*) |
| GET/PUT/PATCH/DELETE | `/api/expenses/{id}` | one of *my* expenses (others → 404); DELETE is a soft delete |
| GET | `/api/people?updated_since=` | my contacts (`linked_username` when linked) |
| POST | `/api/people` | create/update a contact by `client_uuid`; links it by e-mail/phone |
| GET | `/api/splits?updated_since=` | my shares of *other users'* expenses |
| PATCH | `/api/splits/{id}` | `{settled: true}` – by me or by the expense owner |

Errors: `400` with `{field: [messages]}`, `401` without a valid token,
`404` for anything that is not yours.

## Files

| File | Purpose |
|---|---|
| `config/settings.py` | settings (env vars, token auth, pagination) |
| `api/models.py` | Profile, Person, Expense, Split |
| `api/serializers.py` | JSON ↔ models + all validation |
| `api/views.py` | endpoints (owner-scoped querysets, upsert) |
| `api/pagination.py` | pages + `server_time` |
| `api/tests/` | APITestCase tests |
| `api/management/commands/seed_demo.py` | demo data |
