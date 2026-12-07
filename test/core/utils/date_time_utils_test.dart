import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/utils/date_time_utils.dart';

void main() {
  group('DateTimeUtils', () {
    final now = DateTime.utc(2026, 5, 1, 12);

    test('تتعامل مع موعد إغلاق التسجيل', () {
      expect(
        DateTimeUtils.isRegistrationClosed(now, DateTime.utc(2026, 5, 1, 11)),
        isTrue,
      );
      expect(
        DateTimeUtils.isRegistrationClosed(now, DateTime.utc(2026, 5, 1, 12)),
        isTrue,
      );
      expect(
        DateTimeUtils.isRegistrationClosed(now, DateTime.utc(2026, 5, 1, 13)),
        isFalse,
      );
      expect(DateTimeUtils.isRegistrationClosed(now, null), isFalse);
    });

    test('تتعامل مع نهاية الفعالية', () {
      expect(
        DateTimeUtils.isEventEnded(now, DateTime.utc(2026, 5, 1, 11)),
        isTrue,
      );
      expect(DateTimeUtils.isEventEnded(now, now), isTrue);
      expect(
        DateTimeUtils.isEventEnded(now, DateTime.utc(2026, 5, 1, 13)),
        isFalse,
      );
    });
  });
}
