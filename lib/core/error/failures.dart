sealed class Failure implements Exception {
  const Failure(this.message);
  final String message;
}

final class ValidationFailure extends Failure {
  const ValidationFailure(super.message);
}

final class NotFoundFailure extends Failure {
  const NotFoundFailure(super.message);
}

final class ConflictFailure extends Failure {
  const ConflictFailure(super.message);
}

final class AuthorizationFailure extends Failure {
  const AuthorizationFailure(super.message);
}

final class StorageFailure extends Failure {
  const StorageFailure(super.message);
}
