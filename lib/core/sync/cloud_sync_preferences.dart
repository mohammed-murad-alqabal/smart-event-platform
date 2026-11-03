import 'package:shared_preferences/shared_preferences.dart';

/// Stores explicit per-account consent for uploading local outbox records.
final class CloudSyncPreferences {
  const CloudSyncPreferences();

  String _key(String uid) => 'cloud_sync_enabled_${Uri.encodeComponent(uid)}';

  Future<bool> readEnabled(String uid) async {
    if (uid.trim().isEmpty || uid.startsWith('guest-')) return false;
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_key(uid)) ?? false;
  }

  Future<void> saveEnabled(String uid, bool enabled) async {
    if (uid.trim().isEmpty || uid.startsWith('guest-')) {
      throw ArgumentError.value(uid, 'uid', 'المزامنة تتطلب حساب Firebase.');
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_key(uid), enabled);
  }
}
