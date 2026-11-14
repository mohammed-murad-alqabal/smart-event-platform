/// Memoizes successful initialization but allows a later call to retry failure.
final class RetryableInitialization {
  RetryableInitialization(this._initialize);

  final Future<void> Function() _initialize;
  Future<void>? _initialization;

  Future<void> run() async {
    final existing = _initialization;
    if (existing != null) {
      await existing;
      return;
    }

    final attempt = _initialize();
    _initialization = attempt;
    try {
      await attempt;
    } on Object {
      if (identical(_initialization, attempt)) _initialization = null;
      rethrow;
    }
  }
}
