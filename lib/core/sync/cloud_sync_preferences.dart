import 'package:shared_preferences/shared_preferences.dart';

/// Stores explicit per-account sync consent. OS-scheduled background work has
/// its own opt-in so older cloud-sync consent is not silently widened.
final class CloudSyncPreferences {
  const CloudSyncPreferences();

  String _key(String uid) => 'cloud_sync_enabled_${Uri.encodeComponent(uid)}';
  String _startedKey(String uid) =>
      'cloud_sync_started_${Uri.encodeComponent(uid)}';
  String _backgroundConsentKey(String uid) =>
      'cloud_sync_background_consent_${Uri.encodeComponent(uid)}';

  Future<bool> readEnabled(String uid) async {
    if (!_isAccountUid(uid)) return false;
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_key(uid)) ?? false;
  }

  /// Foreground reconnect/resume recovery retains the original cloud-sync opt-in.
  Future<bool> readAutomaticRecoveryEnabled(String uid) async {
    if (!_isAccountUid(uid)) return false;
    final preferences = await SharedPreferences.getInstance();
    return (preferences.getBool(_key(uid)) ?? false) &&
        (preferences.getBool(_startedKey(uid)) ?? false);
  }

  /// Reads the separate background-scheduling consent, independent of whether
  /// the first manual sync has been attempted yet.
  Future<bool> readBackgroundSyncConsent(String uid) async {
    if (!_isAccountUid(uid)) return false;
    final preferences = await SharedPreferences.getInstance();
    return preferences.getBool(_backgroundConsentKey(uid)) ?? false;
  }

  /// Background work is eligible only after cloud consent, a manual attempt,
  /// and the distinct background-sync opt-in are all present for this UID.
  Future<bool> readBackgroundRecoveryEnabled(String uid) async {
    if (!_isAccountUid(uid)) return false;
    final preferences = await SharedPreferences.getInstance();
    return (preferences.getBool(_key(uid)) ?? false) &&
        (preferences.getBool(_startedKey(uid)) ?? false) &&
        (preferences.getBool(_backgroundConsentKey(uid)) ?? false);
  }

  /// Called by the user's explicit first "sync now" action after consent
  /// checks. A failed attempt remains eligible for foreground automatic retry.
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

  /// Records the separate opt-in required for OS-scheduled background sync.
  Future<void> saveBackgroundSyncConsent(String uid, bool enabled) async {
    if (!_isAccountUid(uid)) {
      throw ArgumentError.value(uid, 'uid', 'المزامنة تتطلب حساب Firebase.');
    }
    final preferences = await SharedPreferences.getInstance();
    if (enabled && !(preferences.getBool(_key(uid)) ?? false)) {
      throw StateError('فعّل موافقة المزامنة السحابية أولاً.');
    }
    await preferences.setBool(_backgroundConsentKey(uid), enabled);
  }

  /// Any cloud-consent change resets the first manual-sync gate. Disabling cloud
  /// sync also clears its dependent background consent.
  Future<void> saveEnabled(String uid, bool enabled) async {
    if (!_isAccountUid(uid)) {
      throw ArgumentError.value(uid, 'uid', 'المزامنة تتطلب حساب Firebase.');
    }
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_startedKey(uid), false);
    await preferences.setBool(_key(uid), enabled);
    if (!enabled) {
      await preferences.setBool(_backgroundConsentKey(uid), false);
    }
  }

  static bool _isAccountUid(String uid) {
    final value = uid.trim();
    return value.isNotEmpty && !value.startsWith('guest-');
  }
}
