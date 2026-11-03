import 'package:shared_preferences/shared_preferences.dart';

final class NotificationPreferences {
  const NotificationPreferences();

  static const _enabledKey = 'notifications_enabled';
  static const _pushEnabledKey = 'push_notifications_enabled';

  Future<bool> readEnabled() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_enabledKey) ?? true;
  }

  Future<void> saveEnabled(bool enabled) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_enabledKey, enabled);
  }

  Future<bool> readPushEnabled() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_pushEnabledKey) ?? false;
  }

  Future<void> savePushEnabled(bool enabled) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_pushEnabledKey, enabled);
  }
}
