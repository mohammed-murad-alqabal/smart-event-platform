import 'package:flutter_test/flutter_test.dart';

import '../../../lib/features/events/domain/registration_policy.dart';

void main() {
  final start = DateTime.utc(2026, 12, 1, 10);
  final close = DateTime.utc(2026, 12, 1, 9, 30);

  bool openAt(DateTime now, {DateTime? closesAt, bool withoutClose = false}) =>
      RegistrationPolicy.isOpen(
        status: 'active',
        publicRegistrationEnabled: true,
        startsAt: start,
        closesAt: withoutClose ? null : closesAt ?? close,
        now: now,
      );

  test('التسجيل مفتوح قبل البداية والإغلاق فقط', () {
    expect(openAt(close.subtract(const Duration(microseconds: 1))), isTrue);
    expect(openAt(close), isFalse);
    expect(openAt(start.subtract(const Duration(microseconds: 1))), isFalse);
    expect(openAt(start), isFalse);
    expect(openAt(start.add(const Duration(minutes: 1))), isFalse);
  });

  test('يرفض الفعاليات غير النشطة أو التسجيل العام المغلق', () {
    expect(
      RegistrationPolicy.isOpen(
        status: 'draft',
        publicRegistrationEnabled: true,
        startsAt: start,
        closesAt: close,
        now: close.subtract(const Duration(minutes: 1)),
      ),
      isFalse,
    );
    expect(
      RegistrationPolicy.isOpen(
        status: 'active',
        publicRegistrationEnabled: false,
        startsAt: start,
        closesAt: close,
        now: close.subtract(const Duration(minutes: 1)),
      ),
      isFalse,
    );
  });

  test('يسمح بغياب وقت إغلاق التسجيل قبل بداية الفعالية', () {
    expect(
      openAt(start.subtract(const Duration(seconds: 1)), withoutClose: true),
      isTrue,
    );
  });
}
