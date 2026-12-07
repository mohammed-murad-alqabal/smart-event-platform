import 'package:shared_preferences/shared_preferences.dart';

final class NotificationPreferences {
  const NotificationPreferences();

  static const _enabledKey = 'notifications_enabled';

  Future<bool> readEnabled() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_enabledKey) ?? true;
  }

  Future<void> saveEnabled(bool enabled) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_enabledKey, enabled);
  }
}
