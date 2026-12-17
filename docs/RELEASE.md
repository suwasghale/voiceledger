# Releasing VoiceLedger

How to build a **signed** release, install it, and publish it on Google Play.
No key or password is ever stored in the repository.

## 1. Version number

`pubspec.yaml` holds both numbers Android needs:

```yaml
version: 1.0.0+1
#        │     └─ versionCode: a whole number that must go UP with every upload to Play
#        └─────── versionName: what users see (major.minor.patch)
```

Bump it before every release, e.g. a bug fix → `1.0.1+2`, a new feature →
`1.1.0+3`. Gradle reads it automatically (`flutter.versionCode` /
`flutter.versionName` in `android/app/build.gradle.kts`).

## 2. Create your upload key (once)

Android only installs apps that are signed. The **upload key** proves that
an update comes from you. Create it with `keytool` (it ships with Android
Studio) and **keep the file and passwords safe, outside the project** – a
password manager is ideal. You choose the passwords when keytool asks.

```powershell
New-Item -ItemType Directory -Force $env:USERPROFILE\keys
& "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -genkey -v -keystore $env:USERPROFILE\keys\voiceledger-upload.jks -storetype JKS -keyalg RSA -keysize 2048 -validity 10000 -alias upload
```

Then copy `android/key.properties.example` to `android/key.properties` and
fill in your values. Both `key.properties` and `*.jks` are in `.gitignore`.

```properties
storePassword=…
keyPassword=…
keyAlias=upload
storeFile=C:/Users/<you>/keys/voiceledger-upload.jks
```

`android/app/build.gradle.kts` uses that file for release builds. Release tasks fail if the file is missing. Use debug builds for unsigned development work.

> Google Play App Signing: on first upload, Play creates and keeps the
> *app signing key* that signs what users download. Your upload key only
> proves uploads are yours; if you lose it, Play support can reset it.

## 3. Build

```powershell
flutter clean
flutter pub get
flutter analyze
flutter test

# For Google Play: an Android App Bundle (Play builds optimised APKs from it)
flutter build appbundle --release
#   → build\app\outputs\bundle\release\app-release.aab

# For installing directly on a phone: an APK
flutter build apk --release
#   → build\app\outputs\flutter-apk\app-release.apk

# Smaller APKs, one per processor type (for sharing outside Play)
flutter build apk --release --split-per-abi
```

Check which key signed the APK:

```powershell
$env:JAVA_HOME='C:\Program Files\Android\Android Studio\jbr'; cmd /c "D:\Android\Sdk\build-tools\36.0.0\apksigner.bat verify --print-certs build\app\outputs\flutter-apk\app-release.apk 2>nul"
```

(`cmd /c … 2>nul` hides Java's harmless "restricted method" warnings,
which PowerShell would otherwise show in red.) A debug-signed build shows
`CN=Android Debug`; a release-signed one shows the name you gave keytool.

## 4. Install on a phone

```powershell
flutter devices
D:\Android\Sdk\platform-tools\adb.exe install -r build\app\outputs\flutter-apk\app-release.apk
```

`-r` replaces the installed app and **keeps its data**. (An app signed with
a different key cannot replace it: uninstall first, which deletes its data.)

## 5. Publishing on Google Play – overview

1. **Developer account** – <https://play.google.com/console>, one-time
   registration fee, identity verification.
2. **Create the app** – name *VoiceLedger*, app (not game), free.
3. **Store listing**
   * short description (80 characters) and full description;
   * app icon 512 × 512 PNG → `docs/store/icon-512.png`;
   * feature graphic 1024 × 500;
   * phone and tablet screenshots → `docs/screenshots/`.
4. **App content** (policy forms)
   * **Privacy policy** URL – required because the app uses the
     microphone, location and the camera. Text: [PRIVACY.md](PRIVACY.md)
     (publish it, e.g. with GitHub Pages);
   * **Data safety** — review the actual release configuration and SDKs. Speech may be processed remotely by Android’s provider. Include optional sync of contact information, expenses and coordinates where enabled. Check Maps, document exports and sharing against the final build.
   * **Content rating** questionnaire (IARC) – a finance tool, no
     objectionable content;
   * **Target audience** – adults (18+); ads – none;
   * **App access** – everything works without an account; sync is
     optional.
5. **Testing tracks** – upload the `.aab` to a track:
   * *Internal testing* – up to 100 testers, available within minutes;
   * *Closed testing* – invited groups. New personal developer accounts
     must run a closed test with a minimum number of testers for a minimum
     time before production (check the current rule in the Console);
   * *Open testing* – anyone can join from the Play listing;
   * *Production* – everyone; use a **staged rollout** (e.g. 10 % → 100 %)
     to catch problems early.
6. **Release** – add release notes, review, *Send for review*. Google
   reviews the app (hours to days).
7. **Target API level** – Play requires a recent `targetSdk`; Flutter's
   default (`flutter.targetSdkVersion`) follows it. Update Flutter
   regularly.

## 6. The API in production

Release builds default to a local ledger. To enable account creation and sync, supply a fixed HTTPS origin with `--dart-define=VOICELEDGER_API=https://your-real-host`. Only debug builds expose the development address field. Ship the repository's docs/PRIVACY.md alongside the backend and verify /privacy/ and /delete-account/ on the public host. Review the contact address and Play disclosures before submitting.

The backend requires HTTPS, `DJANGO_DEBUG=0`, a secret `DJANGO_SECRET_KEY`, the real host name in
`DJANGO_ALLOWED_HOSTS`, PostgreSQL instead of SQLite, and a WSGI server
(gunicorn) behind a web server – see Django's deployment checklist:
<https://docs.djangoproject.com/en/5.2/howto/deployment/checklist/>.

## Release checklist

- [ ] `version` bumped in `pubspec.yaml`
- [ ] `flutter analyze` – no issues; `flutter test` – all pass; CI green
- [ ] integration tests pass on a device ([TESTING.md](TESTING.md))
- [ ] manual device checklist done (phone + tablet, light + dark)
- [ ] built with the upload key (`apksigner` does **not** show *Android Debug*)
- [ ] no secrets in Git (`git status` clean, no `key.properties`, `.jks`, `.env`)
- [ ] release notes written, screenshots up to date
