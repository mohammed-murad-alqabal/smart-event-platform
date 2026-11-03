import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_event_platform/core/notifications/notification_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late NotificationPreferences preferences;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    preferences = const NotificationPreferences();
  });

  test(
    'local reminders stay enabled by default while push is opt-in',
    () async {
      expect(await preferences.readEnabled(), isTrue);
      expect(await preferences.readPushEnabled(), isFalse);
    },
  );

  test('push preference persists independently of local reminders', () async {
    await preferences.savePushEnabled(true);

    expect(await preferences.readPushEnabled(), isTrue);
    expect(await preferences.readEnabled(), isTrue);

    await preferences.saveEnabled(false);

    expect(await preferences.readPushEnabled(), isTrue);
    expect(await preferences.readEnabled(), isFalse);
  });
}
