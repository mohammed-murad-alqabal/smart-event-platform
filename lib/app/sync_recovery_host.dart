import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/sync/sync_recovery_coordinator.dart';
import 'app_providers.dart';

final class SyncRecoveryHost extends ConsumerStatefulWidget {
  const SyncRecoveryHost({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<SyncRecoveryHost> createState() => _SyncRecoveryHostState();
}

final class _SyncRecoveryHostState extends ConsumerState<SyncRecoveryHost>
    with WidgetsBindingObserver {
  late final SyncRecoveryCoordinator _coordinator;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final connectivity = Connectivity();
    _coordinator = SyncRecoveryCoordinator(
      connectivityChanges: connectivity.onConnectivityChanged,
      checkConnectivity: connectivity.checkConnectivity,
      hasRecoveryConsent: _hasRecoveryConsent,
      synchronize: () => ref
          .read(syncControllerProvider.notifier)
          .synchronize(initiatedByUser: false),
    );
    unawaited(_coordinator.start());
    unawaited(_restoreBackgroundSchedule());
  }

  Future<void> _restoreBackgroundSchedule() async {
    try {
      final user = await ref.read(currentUserProvider.future);
      if (user == null || user.id.startsWith('guest-')) return;
      await ref
          .read(backgroundSyncSchedulerProvider)
          .scheduleIfAllowed(user.id);
    } on Object {
      // Scheduling is best-effort and must not interrupt foreground recovery.
    }
  }

  Future<bool> _hasRecoveryConsent() async {
    final user = await ref.read(currentUserProvider.future);
    if (user == null || user.id.startsWith('guest-')) return false;
    return ref
        .read(cloudSyncPreferencesProvider)
        .readAutomaticRecoveryEnabled(user.id);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(_coordinator.checkAndRecover());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    unawaited(_coordinator.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
