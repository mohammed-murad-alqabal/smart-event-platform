abstract final class CloudFeatureFlags {
  static const enabled = bool.fromEnvironment(
    'cloud_services_enabled',
    defaultValue: true,
  );

  static const syncEnabled = bool.fromEnvironment(
    'cloud_sync_enabled',
    defaultValue: true,
  );

  static const useFirebaseEmulators = bool.fromEnvironment(
    'use_firebase_emulators',
    defaultValue: false,
  );

  static const firebaseEmulatorHost = String.fromEnvironment(
    'firebase_emulator_host',
    defaultValue: '10.0.2.2',
  );

  static const functionsRegion = 'me-central2';
}
