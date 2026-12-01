import 'package:http/http.dart' as http;

import 'accelerometer_service.dart';
import 'home_widget_service.dart';
import 'launch_actions.dart';
import 'location_service.dart';
import 'map_service.dart';
import 'photo_service.dart';
import 'reminder_service.dart';
import 'share_service.dart';
import 'speech_service.dart';

/// Every service that talks to Android or the network, grouped like
/// `AppRepositories`.
///
/// `main()` passes [AppServices.platform] (our Kotlin channels); widget
/// tests pass fakes. The rest of the app only sees the interfaces.
class AppServices {
  /// Groups existing services (tests use this with fakes).
  const AppServices({
    required this.share,
    required this.speech,
    required this.accelerometer,
    required this.location,
    required this.reminders,
    required this.launch,
    required this.photos,
    required this.maps,
    required this.httpClient,
    required this.homeWidget,
  });

  /// The real services, backed by Kotlin platform channels.
  factory AppServices.platform() => AppServices(
    share: const PlatformShareService(),
    speech: PlatformSpeechService(),
    accelerometer: PlatformAccelerometerService(),
    location: const PlatformLocationService(),
    reminders: const PlatformReminderService(),
    launch: PlatformLaunchActions(),
    photos: PlatformPhotoService(),
    maps: const PlatformMapService(),
    httpClient: http.Client(),
    homeWidget: const PlatformHomeWidgetService(),
  );

  /// Android share sheet.
  final ShareService share;

  /// Speech-to-text.
  final SpeechService speech;

  /// Accelerometer readings (shake-to-log).
  final AccelerometerService accelerometer;

  /// GPS / network location.
  final LocationService location;

  /// Daily reminder notification.
  final ReminderService reminders;

  /// "Open voice capture" requests from notifications / widgets.
  final LaunchActions launch;

  /// Receipt photos (camera + private storage).
  final PhotoService photos;

  /// Google Maps key check and "open in maps app".
  final MapService maps;

  /// HTTP connection to our API (tests pass a `MockClient`).
  final http.Client httpClient;

  /// The "Safe to spend today" home-screen widget.
  final HomeWidgetService homeWidget;
}
