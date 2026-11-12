import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import '../../../lib/features/contacts/data/services/contact_card_qr_codec.dart';

void main() {
  final now = DateTime.utc(2026, 11, 10, 12);
  const shareId = 'abcDEF1234567890_-1234';

  test('ينشئ payload versioned ويطبع العربية مع بيانات اختيارية', () {
    final encoded = ContactCardQrCodec.encodeSelected(
      name: 'أحمد علي',
      company: 'مبادرات تقنية',
      profileEmail: 'ahmad@example.test',
      profilePhone: '+٩٦٧ ٧٧٧-٠٠٠-٠٠٠١',
      shareEmail: true,
      sharePhone: true,
      now: now,
      shareId: shareId,
    );
    final decoded = ContactCardQrCodec.decode(encoded, now: now);

    expect(decoded.name, 'أحمد علي');
    expect(decoded.company, 'مبادرات تقنية');
    expect(decoded.email, 'ahmad@example.test');
    expect(decoded.phone, '+9677770000001');
    expect(decoded.shareId, shareId);
    expect(
      decoded.expiresAt.difference(decoded.issuedAt),
      ContactCardQrCodec.lifetime,
    );
  });

  test('لا يتضمن الحقول غير المختارة إلا كقيم فارغة', () {
    final decoded = ContactCardQrCodec.decode(
      ContactCardQrCodec.encodeSelected(
        name: 'سارة',
        profileEmail: 'sara@example.test',
        profilePhone: '+967777000000',
        shareEmail: false,
        sharePhone: false,
        now: now,
        shareId: shareId,
      ),
      now: now,
    );

    expect(decoded.name, 'سارة');
    expect(decoded.company, isEmpty);
    expect(decoded.email, isEmpty);
    expect(decoded.phone, isEmpty);
  });

  test('يرفض الرمز بعد انتهاء المهلة', () {
    final encoded = ContactCardQrCodec.encode(
      name: 'سارة',
      now: now,
      shareId: shareId,
    );

    expect(
      () => ContactCardQrCodec.decode(
        encoded,
        now: now.add(const Duration(minutes: 10)),
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('يرفض payload يحاول تمديد الصلاحية إلى أكثر من 10 دقائق', () {
    final payload = jsonDecode(
      ContactCardQrCodec.encode(name: 'سارة', now: now, shareId: shareId),
    ) as Map<String, dynamic>;
    payload['expiresAt'] = now
        .add(const Duration(minutes: 11))
        .toIso8601String();

    expect(
      () => ContactCardQrCodec.decode(jsonEncode(payload), now: now),
      throwsA(isA<FormatException>()),
    );
  });

  test('يرفض إصداراً غير مدعوم ووقتاً مستقبلياً وحقولاً غير صالحة', () {
    final encoded = ContactCardQrCodec.encode(
      name: 'سارة',
      now: now,
      shareId: shareId,
    );
    final payload = jsonDecode(encoded) as Map<String, dynamic>;
    final unsupported = Map<String, dynamic>.of(payload)..['version'] = 2;
    expect(
      () => ContactCardQrCodec.decode(jsonEncode(unsupported), now: now),
      throwsA(isA<FormatException>()),
    );

    expect(
      () => ContactCardQrCodec.decode(
        ContactCardQrCodec.encode(
          name: 'سارة',
          now: now.add(const Duration(minutes: 3)),
          shareId: shareId,
        ),
        now: now,
      ),
      throwsA(isA<FormatException>()),
    );
    expect(
      () => ContactCardQrCodec.encode(
        name: 'سارة',
        phone: 'هاتف غير صالح',
        now: now,
        shareId: shareId,
      ),
      throwsA(isA<FormatException>()),
    );
  });

  test('يرفض payload ضخماً أو لا يحمل عقد بطاقة اتصال', () {
    expect(
      () => ContactCardQrCodec.decode(List.filled(2049, 'x').join(), now: now),
      throwsA(isA<FormatException>()),
    );
    expect(
      () =>
          ContactCardQrCodec.decode('{"type":"ticket","version":1}', now: now),
      throwsA(isA<FormatException>()),
    );
  });
}
