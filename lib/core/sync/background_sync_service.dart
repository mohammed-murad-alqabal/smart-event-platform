import 'dart:async';
import 'dart:ui' show DartPluginRegistrant;

import 'package:background_fetch/background_fetch.dart' as background_fetch;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import '../../app/local_app_data.dart';
import '../../firebase_options.dart';
import 'background_sync_fetch_lifecycle.dart';
import 'background_sync_runner.dart';
import 'cloud_sync_preferences.dart';
import 'firestore_sync_adapter.dart';
import 'retryable_initialization.dart';
import 'sync_manager.dart';

const String backgroundSyncUniqueName =
    'com.smarteventplatform.cloud_sync_periodic';
const String backgroundSyncTaskName = 'cloud_sync_periodic';

final BackgroundSyncFetchLifecycle _backgroundFetchLifecycle =
    BackgroundSyncFetchLifecycle();

/// Schedules only best-effort work. Every callback independently verifies the
/// Firebase identity, per-UID consent, prior manual sync and network state.
final class BackgroundSyncScheduler {
  BackgroundSyncScheduler._()
    : _androidInitialization = RetryableInitialization(
        () => Workmanager().initialize(backgroundSyncTaskDispatcher),
      );

  static final BackgroundSyncScheduler instance = BackgroundSyncScheduler._();

  final RetryableInitialization _androidInitialization;
  bool _iosFetchConfigured = false;

  Future<void> initialize() {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return Future<void>.value();
    }
    return _androidInitialization.run();
  }

  /// Returns false when this platform cannot schedule or the UID is not yet
  /// eligible after cloud consent, a separate background opt-in, and a manual attempt.
  Future<bool> scheduleIfAllowed(String uid) async {
    try {
      if (!await const CloudSyncPreferences().readBackgroundRecoveryEnabled(
        uid,
      )) {
        return false;
      }
      switch (defaultTargetPlatform) {
        case TargetPlatform.android:
          await initialize();
          await Workmanager().registerPeriodicTask(
            backgroundSyncUniqueName,
            backgroundSyncTaskName,
            frequency: const Duration(hours: 6),
            constraints: Constraints(networkType: NetworkType.connected),
            existingWorkPolicy: ExistingPeriodicWorkPolicy.keep,
          );
          return true;
        case TargetPlatform.iOS:
          if (!_iosFetchConfigured) {
            await background_fetch.BackgroundFetch.configure(
              background_fetch.BackgroundFetchConfig(
                minimumFetchInterval: 15,
                enableHeadless: false,
              ),
              backgroundSyncFetchCallback,
              backgroundSyncFetchTimeoutCallback,
            );
            _iosFetchConfigured = true;
          }
          await background_fetch.BackgroundFetch.start();
          return true;
        default:
          return false;
      }
    } on Object {
      // Scheduling failure must never block local use or a user-started sync.
      return false;
    }
  }

  Future<void> cancel() async {
    try {
      switch (defaultTargetPlatform) {
        case TargetPlatform.android:
          await Workmanager().cancelByUniqueName(backgroundSyncUniqueName);
          return;
        case TargetPlatform.iOS:
          await background_fetch.BackgroundFetch.stop();
          _iosFetchConfigured = false;
          return;
        default:
          return;
      }
    } on Object {
      // The persisted consent gate remains authoritative if native cancellation
      // is unavailable; a stale scheduled callback will then become a no-op.
    }
  }
}

@pragma('vm:entry-point')
void backgroundSyncTaskDispatcher() {
  Workmanager().executeTask((taskName, _) async {
    if (taskName != backgroundSyncTaskName) return true;
    return runBackgroundSyncOnce();
  });
}

@pragma('vm:entry-point')
Future<void> backgroundSyncFetchCallback(String taskId) async {
  await _backgroundFetchLifecycle.run(
    taskId: taskId,
    work: (shouldContinue) async {
      await runBackgroundSyncOnce(shouldContinue: shouldContinue);
    },
    finish: (id) {
      background_fetch.BackgroundFetch.finish(id);
    },
  );
}

@pragma('vm:entry-point')
Future<void> backgroundSyncFetchTimeoutCallback(String taskId) async {
  _backgroundFetchLifecycle.timeout(
    taskId: taskId,
    finish: (id) {
      background_fetch.BackgroundFetch.finish(id);
    },
  );
}

/// Shared entry point for Android WorkManager and iOS Background Fetch.
/// No UID is read from scheduler payloads or written to logs.
Future<bool> runBackgroundSyncOnce({
  Future<bool> Function()? shouldContinue,
}) async {
  try {
    WidgetsFlutterBinding.ensureInitialized();
    DartPluginRegistrant.ensureInitialized();
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
    }

    final auth = FirebaseAuth.instance;
    final preferences = const CloudSyncPreferences();
    Future<bool> maySync(String uid) async {
      if (auth.currentUser?.uid != uid) return false;
      if (!await preferences.readBackgroundRecoveryEnabled(uid)) return false;
      return shouldContinue == null || await shouldContinue();
    }

    return await BackgroundSyncRunner(
      readCurrentUid: () => _readAuthenticatedUid(auth),
      hasBackgroundConsent: maySync,
      hasNetwork: () async {
        final results = await Connectivity().checkConnectivity();
        return results.any((result) => result != ConnectivityResult.none);
      },
      synchronize: (uid) async {
        if (!await maySync(uid)) return;
        final data = await LocalAppData.open(
          scopeUid: uid,
          remoteAdapter: FirestoreRemoteSyncAdapter(
            auth: auth,
            firestore: FirebaseFirestore.instance,
          ),
        );
        try {
          // Recheck immediately before reading or writing this UID's data.
          if (!await maySync(uid)) return;
          final snapshot = await data.syncManager.synchronize(
            ownerUid: uid,
            shouldContinue: () => maySync(uid),
          );
          if (!await maySync(uid)) return;
          if (snapshot.availability == SyncAvailability.failed ||
              snapshot.pendingCount > 0) {
            throw StateError('لم تكتمل مزامنة الخلفية.');
          }
        } finally {
          await data.database.close();
        }
      },
    ).run();
  } on Object {
    return false;
  }
}

Future<String?> _readAuthenticatedUid(FirebaseAuth auth) async {
  final active = auth.currentUser;
  if (active != null) return active.uid;
  try {
    final restored = await auth.authStateChanges().first.timeout(
      const Duration(seconds: 10),
      onTimeout: () => null,
    );
    return restored?.uid;
  } on Object {
    return null;
  }
}
