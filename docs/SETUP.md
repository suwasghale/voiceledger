# VoiceLedger – Development Environment Setup

This file records every tool installed to build VoiceLedger and the exact steps, so the
setup can be shown in the video and repeated on another Windows computer.

Set up on: **30 November 2026**, Acer Nitro laptop.

## 1. Machine checked before installing

| Check | Value |
|---|---|
| OS | Windows 11 Home, build 26300 |
| CPU | AMD Ryzen 7 260 (8 cores / 16 threads), virtualization enabled in BIOS |
| RAM | 15.3 GB |
| Disk | C: ~28 GB free (tight), D: ~110 GB free → heavy Android folders placed on D: |
| Already installed | Git 2.55, Python 3.14, VS Code 1.148 (kept, not reinstalled) |

## 2. Installed tools and versions

| Tool | Version | Location |
|---|---|---|
| Git | 2.55.0.windows.5 | `C:\Program Files\Git` (already present) |
| Flutter SDK | 3.50.1, channel stable (rev ae9b586f34) | `C:\dev\flutter` |
| Dart SDK | 3.14.0 (bundled with Flutter) | `C:\dev\flutter\bin\cache\dart-sdk` |
| DevTools | 2.61.0 | bundled with Flutter |
| Android Studio | 2026.2.2 ("Rabbit 2 Patch 3"), build 262.10968.63 | `C:\Program Files\Android\Android Studio` |
| Java (JBR, bundled with Android Studio) | OpenJDK 25.0.4.1 | `...\Android Studio\jbr` |
| Android SDK | – | `D:\Android\Sdk` |
| Android SDK Platform | 37.0 (36 also installed by Gradle) | `D:\Android\Sdk\platforms` |
| Android SDK Build-Tools | 36.0.0 | |
| Android SDK Platform-Tools (adb) | 37.0.3 (adb 1.0.41) | |
| Android SDK Command-line Tools | 23.0 | `D:\Android\Sdk\cmdline-tools\latest` |
| Android Emulator | 37.3.10 | |
| Android NDK | 28.2.13676358 (required by Flutter's Gradle plugin) | `D:\Android\Sdk\ndk` |
| Google USB Driver | 13.0 | `D:\Android\Sdk\extras\google\usb_driver` |
| System image | Android 37, Google Play, x86_64 | |
| Gradle (per project, via wrapper) | 9.5.0 | cache in `D:\gradle` |
| Android Studio plugins | Flutter, Dart | |
| VS Code | 1.148.0 | already present |
| VS Code extensions | Dart-Code.dart-code 3.146.0, Dart-Code.flutter 3.146.0 | |
| Python (for Django backend) | 3.14.0 (Django 5.2 LTS supports it) | already present |

## 3. Environment variables (User scope)

| Variable | Value | Why |
|---|---|---|
| `Path` (appended) | `C:\dev\flutter\bin` | run `flutter` / `dart` from any terminal |
| `ANDROID_HOME` | `D:\Android\Sdk` | where Flutter/Gradle find the Android SDK |
| `ANDROID_AVD_HOME` | `D:\Android\avd` | emulators stored on D: (each can grow to several GB) |
| `GRADLE_USER_HOME` | `D:\gradle` | Gradle download/build cache on D: |

Also: `flutter config --android-sdk D:\Android\Sdk`.

## 4. Step by step

### 4.1 Check the machine (PowerShell, no admin)
```powershell
Get-CimInstance Win32_OperatingSystem | Select-Object Caption, BuildNumber, TotalVisibleMemorySize
Get-PSDrive -PSProvider FileSystem
Get-CimInstance Win32_Processor | Select-Object Name, VirtualizationFirmwareEnabled
```
Task Manager → Performance → CPU should show **Virtualization: Enabled**.

### 4.2 Git
Already installed. Identity checked with:
```powershell
git config --global user.name
git config --global user.email
```
(If missing: `winget install --id Git.Git -e`, then `git config --global user.name "..."` and `user.email`.)

### 4.3 Flutter SDK
```powershell
New-Item -ItemType Directory -Force C:\dev
git clone https://github.com/flutter/flutter.git -b stable C:\dev\flutter
```
Add `C:\dev\flutter\bin` to the **User** Path (Settings → System → About → Advanced system
settings → Environment Variables → User variables → Path → New). Open a **new** terminal:
```powershell
flutter --version
dart --version
```

### 4.4 Android Studio (admin PowerShell)
```powershell
winget install --id Google.AndroidStudio -e
```
Because WSL/Hyper-V is active on this laptop, the emulator needs **Windows Hypervisor Platform**
(admin PowerShell, then reboot):
```powershell
Enable-WindowsOptionalFeature -Online -FeatureName HypervisorPlatform -All -NoRestart
```
After the reboot: open Android Studio → *Do not import settings* → **Custom** install → SDK
location `D:\Android\Sdk` → accept all licences → Finish.

> Note: on this machine the wizard still installed the SDK into the default
> `%LOCALAPPDATA%\Android\Sdk`. It was moved afterwards with
> `robocopy <old> D:\Android\Sdk /E /MOVE` and Android Studio was pointed to it in
> *Settings → Languages & Frameworks → Android SDK → Edit*.

### 4.5 SDK components
In Android Studio: *More Actions → SDK Manager → SDK Tools*, tick **Android SDK Command-line
Tools (latest)**, **Android SDK Platform-Tools**, **Android Emulator**, **Google USB Driver**,
and **NDK (Side by side) 28.2.13676358**. Or from the command line (with
`JAVA_HOME` = Android Studio's `jbr` folder):
```powershell
sdkmanager "extras;google;usb_driver" "ndk;28.2.13676358"
```

### 4.6 Plugins
Android Studio: *Plugins → Marketplace → Flutter* (installs Dart too).
VS Code:
```powershell
code --install-extension Dart-Code.dart-code
code --install-extension Dart-Code.flutter
```

### 4.7 Flutter doctor
```powershell
flutter config --android-sdk D:\Android\Sdk
flutter doctor --android-licenses
flutter doctor -v
```
Result on 30 Nov 2026: **"No issues found!"** – Android toolchain ✔ (SDK 36.0.0 build tools,
platform android-37.0, all licences accepted).

### 4.8 Emulators
`emulator -accel-check` → *"WHPX(10.0.26300) is installed and usable."*

| AVD name | Device | Screen | RAM | Use |
|---|---|---|---|---|
| `VL_Phone_API37` | Pixel 8 | 1080×2400 | 2 GB | phone portrait/landscape |
| `VL_Tablet_API37` | Pixel Tablet | 2560×1600 | 2 GB | tablet / two-pane layout |

Both: Android 37 Google Play x86_64 image, Quick Boot (cold boot off), 6 GB data partition.
Created in Android Studio *Device Manager → Create Virtual Device*, or:
```powershell
avdmanager create avd --name VL_Phone_API37 --package "system-images;android-37.0;google_apis_playstore;x86_64" --device pixel_8
avdmanager create avd --name VL_Tablet_API37 --package "system-images;android-37.0;google_apis_playstore;x86_64" --device pixel_tablet
```
Low-resource start (close Chrome and other heavy apps first, run one emulator at a time):
```powershell
emulator -avd VL_Phone_API37 -no-boot-anim
```

### 4.9 Real Android phone
Test phone: **Samsung Galaxy A5 (2017), SM-A520F, Android 8.0 (API 26)**, arm64, ADB serial
`52008b015944653d`. Flutter 3.50's minimum is API 24, so it is supported. Windows used
Samsung's own USB driver automatically (no extra driver needed).

> A Redmi 13 was tried first: Xiaomi hides **USB debugging** under *Settings → Additional
> settings → Developer options* and needs a Mi account sign-in to enable it.

1. Settings → About phone → Software information → tap **Build number** 7 times.
2. Settings → Developer options → **USB debugging** ON.
3. Connect with a USB **data** cable, choose *File transfer*, accept the **Allow USB debugging?**
   RSA prompt (tick *Always allow*).
4. Check: `adb devices` and `flutter devices`.
5. If Windows does not detect the phone: Device Manager → the phone → Update driver →
   Browse → `D:\Android\Sdk\extras\google\usb_driver`.

### 4.10 Smoke test
```powershell
flutter create --org com.example --platforms android hello_test
cd hello_test
flutter run -d emulator-5554
```
First Gradle build ≈ 3 min (downloads Gradle 9.5.0, NDK, Platform 36). Changed the text in
`lib/main.dart` and pressed **r**: *"Reloaded 1 of 1051 libraries"* in ~0.6 s on the
emulator and ~2.1 s on the Galaxy A5, counter state kept. The throw-away app was then deleted.

## 5. Google Maps API key (for the spending-map feature)

1. Debug signing SHA-1 (used to restrict the key):
   ```powershell
   & "C:\Program Files\Android\Android Studio\jbr\bin\keytool.exe" -list -v -alias androiddebugkey -keystore "$env:USERPROFILE\.android\debug.keystore" -storepass android -keypass android
   ```
   Debug SHA-1 on this laptop: `74:D1:15:7C:00:50:8D:54:0F:51:30:BB:57:C2:B3:E3:B9:32:49:13`
   (debug keys only; the release key has a different fingerprint and is never committed).
2. https://console.cloud.google.com → new project **VoiceLedger** → *APIs & Services →
   Library* → enable **Maps SDK for Android**.
3. *APIs & Services → Credentials → Create credentials → API key* → *Edit* → Application
   restriction **Android apps** → add package name + SHA-1 above → API restriction
   **Maps SDK for Android** only.
4. Put the key in `android/local.properties` (git-ignored) as `MAPS_API_KEY=...` – never in Git.

Google Maps Platform requires a **billing account (credit/debit card)** to be attached to the
project, even though map loads in the Maps SDK for Android are currently free of charge. Set
a budget alert. Without a key the app still works; the map screen shows a fallback message.

## 6. Backend (Python)
Python 3.14 is used with Django 5.2 LTS. The virtual environment is created in the backend
phase:
```powershell
cd backend
py -3.14 -m venv .venv
.\.venv\Scripts\Activate.ps1
```

## 7. Known issues met during setup
- `Expand-Archive` fails on very long paths – use `tar -xf` or `robocopy` instead.
- When calling `sdkmanager.bat` from PowerShell, quote package names twice
  (`'"ndk;28.2.13676358"'`), otherwise the `;` splits the argument.
- `sdkmanager` now prints a deprecation notice and forwards to the new `android sdk` CLI; it
  still works.
- Emulator logs `glAttachShader ... error 0x502` on AMD Radeon graphics – harmless.
- The emulator's Bluetooth service may crash on first boot – unrelated to Flutter.
