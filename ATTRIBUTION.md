# Attribution

## Use of an AI assistant

I used an AI assistant (Claude, by Anthropic) to help plan, write and test the
code of this project. I reviewed, ran and tested all of it myself and can
explain every part; the recorded video walks through the code in my own words.

## Assets

| Asset | Source | Licence |
|---|---|---|
| Poppins font (`assets/fonts/`) | Google Fonts – https://github.com/google/fonts/tree/main/ofl/poppins | SIL Open Font License 1.1 (`assets/fonts/OFL.txt`) |
| Logo and empty-state images (`assets/images/`) | Drawn for this project by `tool/generate_images.ps1` | Own work |
| App icon PNGs (`android/app/src/main/res/mipmap-*`, `docs/store/icon-512.png`) | Drawn by `tool/generate_images.ps1 -Icons` | Own work |
| Adaptive icon and splash vectors (`res/drawable/ic_launcher_*.xml`) | Own design; mic path from Material Icons "mic" – https://fonts.google.com/icons | Apache 2.0 (mic path) |
| Material Icons | Bundled with Flutter | Apache 2.0 |
| Notification icon path (`android/app/src/main/res/drawable/ic_stat_mic.xml`) | Material Icons "mic" – https://fonts.google.com/icons | Apache 2.0 |

## Documentation and references

Code that follows an example from documentation cites the URL in a comment next to it.

| Topic | URL |
|---|---|
| Resolution-aware image assets | https://docs.flutter.dev/ui/assets/assets-and-images#resolution-aware |
| Material 3 window size classes (breakpoints) | https://m3.material.io/foundations/layout/applying-layout/window-size-classes |
| Effective Dart style guide | https://dart.dev/effective-dart |
| Android Gradle config for Flutter | https://flutter.dev/to/review-gradle-config |
| Platform channels (MethodChannel / EventChannel) | https://docs.flutter.dev/platform-integration/platform-channels |
| Android share intent | https://developer.android.com/training/sharing/send |
| Android SpeechRecognizer | https://developer.android.com/reference/android/speech/SpeechRecognizer |
| Runtime permissions | https://developer.android.com/training/permissions/requesting |
| Motion sensors (accelerometer) | https://developer.android.com/develop/sensors-and-location/sensors/sensors_motion |
| LocationManager | https://developer.android.com/reference/android/location/LocationManager |
| Scheduling alarms | https://developer.android.com/develop/background-work/services/alarms/schedule |
| Building notifications | https://developer.android.com/develop/ui/views/notifications/build-notification |
| image_picker | https://pub.dev/packages/image_picker |
| path_provider (app documents folder) | https://pub.dev/packages/path_provider |
| google_maps_flutter (setup, API key in manifest) | https://pub.dev/packages/google_maps_flutter |
| Maps API key from `local.properties` | https://developers.google.com/maps/documentation/android-sdk/secrets-gradle-plugin |
| `geo:` URI intent (open a place in a maps app) | https://developer.android.com/guide/components/intents-common#Maps |
| Equirectangular projection | https://en.wikipedia.org/wiki/Equirectangular_projection |
| Django 5.2 documentation (models, constraints, management commands) | https://docs.djangoproject.com/en/5.2/ |
| Django REST Framework (serializers, viewsets, routers, TokenAuthentication, pagination, APITestCase) | https://www.django-rest-framework.org/ |
| `http` package and `MockClient` | https://pub.dev/packages/http |
| Fetch data from the internet (Flutter cookbook) | https://docs.flutter.dev/cookbook/networking/fetch-data |
| Android emulator networking (10.0.2.2) | https://developer.android.com/studio/run/emulator-networking |
| Network security configuration (cleartext HTTP) | https://developer.android.com/privacy-and-security/security-config |
| App widgets (AppWidgetProvider, RemoteViews, widget info XML) | https://developer.android.com/develop/ui/views/appwidgets/overview |
| Let users pin a widget (`requestPinAppWidget`) | https://developer.android.com/develop/ui/views/appwidgets/configuration#pin |
| Adaptive and themed app icons | https://developer.android.com/develop/ui/views/launch/icon_design_adaptive |
| Splash screens (Android 12 SplashScreen API) | https://developer.android.com/develop/ui/views/launch/splash-screen |
| Build and release an Android app (Flutter) | https://docs.flutter.dev/deployment/android |
| Sign your app / Play App Signing | https://developer.android.com/studio/publish/app-signing |
| Theme-aware widget colours (`RemoteViews.setColorStateList`) | https://developer.android.com/reference/android/widget/RemoteViews#setColorStateList(int,%20java.lang.String,%20int) |
