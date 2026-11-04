class RegistrationPolicy {
  const RegistrationPolicy._();

  /// Registration is open strictly before both the event start and close time.
  /// Equality is closed, matching the event-details UI and local transaction.
  static bool isOpen({
    required String status,
    required bool publicRegistrationEnabled,
    required DateTime startsAt,
    required DateTime? closesAt,
    required DateTime now,
  }) {
    if (!publicRegistrationEnabled || status != 'active') return false;
    if (!startsAt.isAfter(now)) return false;
    return closesAt == null || closesAt.isAfter(now);
  }
}
