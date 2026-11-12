import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';

/// Retries an already-started, explicitly consented sync when connectivity
/// returns or the application resumes. It never starts an initial sync by
/// itself: the user must press the existing manual sync action once first.
final class SyncRecoveryCoordinator {
  SyncRecoveryCoordinator({
    required Stream<List<ConnectivityResult>> connectivityChanges,
    required Future<List<ConnectivityResult>> Function() checkConnectivity,
    required Future<bool> Function() hasRecoveryConsent,
    required Future<void> Function() synchronize,
    this.onError,
  }) : _connectivityChanges = connectivityChanges,
       _checkConnectivity = checkConnectivity,
       _hasRecoveryConsent = hasRecoveryConsent,
       _synchronize = synchronize;

  final Stream<List<ConnectivityResult>> _connectivityChanges;
  final Future<List<ConnectivityResult>> Function() _checkConnectivity;
  final Future<bool> Function() _hasRecoveryConsent;
  final Future<void> Function() _synchronize;
  final void Function(Object error)? onError;

  StreamSubscription<List<ConnectivityResult>>? _subscription;
  Future<void>? _activeAttempt;
  bool _disposed = false;

  Future<void> start() async {
    if (_disposed) return;
    _subscription ??= _connectivityChanges.listen((results) {
      if (_hasNetwork(results)) unawaited(_attemptRecovery());
    }, onError: (Object error) => _report(error));
    await checkAndRecover();
  }

  /// Called when the app returns to foreground. Connectivity is rechecked
  /// because some platforms do not emit a reliable transition while paused.
  Future<void> checkAndRecover() async {
    if (_disposed) return;
    try {
      final results = await _checkConnectivity();
      if (_hasNetwork(results)) await _attemptRecovery();
    } on Object catch (error) {
      _report(error);
    }
  }

  Future<void> _attemptRecovery() async {
    if (_disposed) return;
    final active = _activeAttempt;
    if (active != null) {
      await active;
      return;
    }

    late final Future<void> attempt;
    attempt = _recover().whenComplete(() {
      if (identical(_activeAttempt, attempt)) _activeAttempt = null;
    });
    _activeAttempt = attempt;
    await attempt;
  }

  Future<void> _recover() async {
    try {
      if (!await _hasRecoveryConsent()) return;
      await _synchronize();
    } on Object catch (error) {
      _report(error);
    }
  }

  void _report(Object error) {
    try {
      onError?.call(error);
    } on Object {
      // A reporting callback must not break automatic recovery.
    }
  }

  static bool _hasNetwork(List<ConnectivityResult> results) =>
      results.any((result) => result != ConnectivityResult.none);

  Future<void> dispose() async {
    _disposed = true;
    await _subscription?.cancel();
    _subscription = null;
  }
}
