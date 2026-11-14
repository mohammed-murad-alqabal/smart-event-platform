typedef BackgroundSyncFetchContinue = Future<bool> Function();
typedef BackgroundSyncFetchWork = Future<void> Function(
  BackgroundSyncFetchContinue shouldContinue,
);
typedef BackgroundSyncFetchFinish = void Function(String taskId);

/// Coordinates one iOS Background Fetch callback and its timeout callback.
///
/// A timeout cannot cancel a network request already in progress, but it
/// prevents the sync loop from starting its next pull or push. Task identifiers
/// may be reused by the plugin, so state is reset for each completed run.
final class BackgroundSyncFetchLifecycle {
  final Map<String, _BackgroundFetchState> _states = {};

  Future<void> run({
    required String taskId,
    required BackgroundSyncFetchWork work,
    required BackgroundSyncFetchFinish finish,
  }) async {
    final previous = _states[taskId];
    if (previous != null && previous.runStarted && !previous.finished) return;
    final state = previous != null && !previous.runStarted && previous.cancelled
        ? previous
        : _BackgroundFetchState();
    state.runStarted = true;
    _states[taskId] = state;

    try {
      if (!state.cancelled) {
        await work(() async => !state.cancelled);
      }
    } finally {
      _finishOnce(taskId, state, finish);
    }
  }

  /// Cancels future sync steps and finishes this native task at most once.
  void timeout({
    required String taskId,
    required BackgroundSyncFetchFinish finish,
  }) {
    final state = _states.putIfAbsent(taskId, _BackgroundFetchState.new);
    state.cancelled = true;
    _finishOnce(taskId, state, finish);
  }

  void _finishOnce(
    String taskId,
    _BackgroundFetchState state,
    BackgroundSyncFetchFinish finish,
  ) {
    if (state.finished) return;
    state.finished = true;
    finish(taskId);
  }
}

final class _BackgroundFetchState {
  bool cancelled = false;
  bool finished = false;
  bool runStarted = false;
}
