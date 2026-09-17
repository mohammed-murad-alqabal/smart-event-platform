abstract final class DateTimeUtils {
  static bool isRegistrationClosed(DateTime now, DateTime? closesAt) =>
      closesAt != null && !now.isBefore(closesAt);

  static bool isEventEnded(DateTime now, DateTime endsAt) =>
      !now.isBefore(endsAt);
}
