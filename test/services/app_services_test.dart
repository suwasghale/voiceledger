import 'package:flutter_test/flutter_test.dart';
import 'package:voiceledger/services/app_services.dart';

/// The real bundle used by main(): every service is created (none of them
/// talks to Android until it is used).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('AppServices.platform() creates every service', () {
    final AppServices services = AppServices.platform();
    expect(services.share, isNotNull);
    expect(services.speech, isNotNull);
    expect(services.accelerometer, isNotNull);
    expect(services.location, isNotNull);
    expect(services.reminders, isNotNull);
    expect(services.launch, isNotNull);
    expect(services.photos, isNotNull);
    expect(services.maps, isNotNull);
    expect(services.homeWidget, isNotNull);
    services.httpClient.close();
  });
}
