typedef BackgroundSyncUidReader = Future<String?> Function();
typedef BackgroundSyncConsentReader = Future<bool> Function(String uid);
typedef BackgroundSyncNetworkReader = Future<bool> Function();
typedef BackgroundSyncAction = Future<void> Function(String uid);

/// Gates an OS-scheduled sync attempt before it can touch account data.
///
/// The task intentionally receives no UID from scheduler input. It resolves the
/// currently authenticated account and rechecks identity and the separate
/// background opt-in just before synchronization. A missing account or revoked
/// consent is a successful no-op; transient failures return `false` for the
/// caller to handle using its platform-specific retry behavior.
final class BackgroundSyncRunner {
  const BackgroundSyncRunner({
    required BackgroundSyncUidReader readCurrentUid,
    required BackgroundSyncConsentReader hasBackgroundConsent,
    required BackgroundSyncNetworkReader hasNetwork,
    required BackgroundSyncAction synchronize,
  }) : _readCurrentUid = readCurrentUid,
       _hasBackgroundConsent = hasBackgroundConsent,
       _hasNetwork = hasNetwork,
       _synchronize = synchronize;

  final BackgroundSyncUidReader _readCurrentUid;
  final BackgroundSyncConsentReader _hasBackgroundConsent;
  final BackgroundSyncNetworkReader _hasNetwork;
  final BackgroundSyncAction _synchronize;

  /// Returns `true` for success/no-op and `false` for a transient failure.
  /// WorkManager retries `false`; iOS waits for a later system fetch event.
  Future<bool> run() async {
    try {
      final uid = (await _readCurrentUid())?.trim();
      if (uid == null || uid.isEmpty || uid.startsWith('guest-')) return true;
      if (!await _hasBackgroundConsent(uid)) return true;
      if (!await _hasNetwork()) return false;

      // Account changes or consent withdrawal during the initial checks must
      // prevent this attempt from entering the sync manager.
      if ((await _readCurrentUid())?.trim() != uid) return true;
      if (!await _hasBackgroundConsent(uid)) return true;

      await _synchronize(uid);
      return true;
    } on Object {
      return false;
    }
  }
}
