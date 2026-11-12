import 'package:shared_preferences/shared_preferences.dart';

/// Stores explicit per-account consent and whether the user has initiated the
/// first sync manually. Automatic recovery is disabled until both are true.
final class CloudSyncPreferences {
  const CloudSyncPreferences();

  String _key(String uid) => 'cloud_sync_enabled_${Uri.encodeComponent(uid)}';
  String _startedKey(String uid) =>
      'cloud_sync_started_${Uri.encodeComponent(uid)}';

  Future<bool> readEnabled(String uid) async {
    if (!_isAccountUid(uid)) return false;
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_key(uid)) ?? false;
  }

  Future<bool> readAutomaticRecoveryEnabled(String uid) async {
    if (!_isAccountUid(uid)) return false;
    final preferences = await SharedPreferences.getInstance();
    return (preferences.getBool(_key(uid)) ?? false) &&
        (preferences.getBool(_startedKey(uid)) ?? false);
  }

  /// Called by the user's explicit first "sync now" action after consent
  /// checks. A failed attempt remains eligible for automatic retry.
  Future<void> markManualSyncStarted(String uid) async {
    if (!_isAccountUid(uid)) {
      throw ArgumentError.value(uid, 'uid', 'المزامنة تتطلب حساب Firebase.');
    }
    final preferences = await SharedPreferences.getInstance();
    if (!(preferences.getBool(_key(uid)) ?? false)) {
      throw StateError('المزامنة تتطلب موافقة سحابية مفعلة.');
    }
    await preferences.setBool(_startedKey(uid), true);
  }

  /// Any consent change resets automatic recovery. Re-enabling requires the
  /// user to press the first manual sync action again.
  Future<void> saveEnabled(String uid, bool enabled) async {
    if (!_isAccountUid(uid)) {
      throw ArgumentError.value(uid, 'uid', 'المزامنة تتطلب حساب Firebase.');
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_startedKey(uid), false);
    await preferences.setBool(_key(uid), enabled);
  }

  static bool _isAccountUid(String uid) {
    final value = uid.trim();
    return value.isNotEmpty && !value.startsWith('guest-');
  }
}
