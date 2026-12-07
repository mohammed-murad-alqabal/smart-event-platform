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

  test('reminders are enabled locally by default', () async {
    expect(await preferences.readEnabled(), isTrue);
  });

  test('local reminder preference persists', () async {
    await preferences.saveEnabled(false);
    expect(await preferences.readEnabled(), isFalse);

    await preferences.saveEnabled(true);
    expect(await preferences.readEnabled(), isTrue);
  });
}
