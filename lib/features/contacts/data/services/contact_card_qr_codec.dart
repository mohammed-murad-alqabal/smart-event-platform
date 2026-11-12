import 'dart:convert';
import 'dart:math';

final class ContactCardQrPayload {
  const ContactCardQrPayload({
    required this.shareId,
    required this.name,
    required this.company,
    required this.email,
    required this.phone,
    required this.issuedAt,
    required this.expiresAt,
  });

  final String shareId;
  final String name;
  final String company;
  final String email;
  final String phone;
  final DateTime issuedAt;
  final DateTime expiresAt;
}

/// Versioned, short-lived contact-card payload for an explicitly shared QR.
///
/// This codec provides validation and expiry only. The JSON is not signed or
/// encrypted; a receiver must not treat the contents as verified identity.
abstract final class ContactCardQrCodec {
  static const Duration lifetime = Duration(minutes: 10);
  static const int _maxPayloadLength = 2048;
  static final RegExp _shareIdPattern = RegExp(r'^[A-Za-z0-9_-]{20,24}$');
  static final RegExp _emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');

  static String encode({
    required String name,
    String company = '',
    String email = '',
    String phone = '',
    DateTime? now,
    String? shareId,
  }) {
    final issuedAt = (now ?? DateTime.now()).toUtc();
    final cleanName = _cleanText(name, field: 'الاسم', maxLength: 120);
    if (cleanName.isEmpty) throw const FormatException('الاسم مطلوب.');

    final cleanCompany = _cleanText(company, field: 'الجهة', maxLength: 120);
    final cleanEmail = _cleanText(email, field: 'البريد', maxLength: 254);
    if (cleanEmail.isNotEmpty && !_emailPattern.hasMatch(cleanEmail)) {
      throw const FormatException('صيغة البريد الإلكتروني غير صالحة.');
    }
    final cleanPhone = _normalizePhone(phone);
    final id = shareId ?? _newShareId();
    if (!_shareIdPattern.hasMatch(id)) {
      throw const FormatException('معرّف مشاركة البطاقة غير صالح.');
    }

    final data = <String, Object>{
      'type': 'smart-event-contact',
      'version': 1,
      'shareId': id,
      'issuedAt': issuedAt.toIso8601String(),
      'expiresAt': issuedAt.add(lifetime).toIso8601String(),
      'name': cleanName,
      'company': cleanCompany,
      'email': cleanEmail,
      'phone': cleanPhone,
    };
    final encoded = jsonEncode(data);
    if (encoded.length > _maxPayloadLength) {
      throw const FormatException('بيانات بطاقة الاتصال أطول من المسموح.');
    }
    return encoded;
  }

  static String encodeSelected({
    required String name,
    required String profileEmail,
    required String profilePhone,
    required bool shareEmail,
    required bool sharePhone,
    String company = '',
    DateTime? now,
    String? shareId,
  }) => encode(
    name: name,
    company: company,
    email: shareEmail ? profileEmail : '',
    phone: sharePhone ? profilePhone : '',
    now: now,
    shareId: shareId,
  );

  static ContactCardQrPayload decode(String rawValue, {DateTime? now}) {
    if (rawValue.isEmpty || rawValue.length > _maxPayloadLength) {
      throw const FormatException('حجم رمز بطاقة الاتصال غير صالح.');
    }

    final decoded = jsonDecode(rawValue);
    if (decoded is! Map<String, dynamic> ||
        decoded['type'] != 'smart-event-contact' ||
        decoded['version'] != 1) {
      throw const FormatException('نوع أو إصدار بطاقة الاتصال غير مدعوم.');
    }

    final shareId = _requiredString(decoded, 'shareId');
    if (!_shareIdPattern.hasMatch(shareId)) {
      throw const FormatException('معرّف مشاركة البطاقة غير صالح.');
    }
    final issuedAt = _parseTime(decoded['issuedAt'], 'issuedAt');
    final expiresAt = _parseTime(decoded['expiresAt'], 'expiresAt');
    final currentTime = (now ?? DateTime.now()).toUtc();
    if (!expiresAt.isAfter(currentTime)) {
      throw const FormatException(
        'انتهت صلاحية بطاقة الاتصال؛ اطلب رمزاً جديداً.',
      );
    }
    if (issuedAt.isAfter(currentTime.add(const Duration(minutes: 2))) ||
        !expiresAt.isAfter(issuedAt) ||
        expiresAt.difference(issuedAt) > lifetime ||
        currentTime.difference(issuedAt) > lifetime) {
      throw const FormatException('وقت صلاحية بطاقة الاتصال غير صالح.');
    }

    final name = _cleanText(
      _requiredString(decoded, 'name'),
      field: 'الاسم',
      maxLength: 120,
    );
    if (name.isEmpty) throw const FormatException('اسم بطاقة الاتصال مطلوب.');
    final company = _cleanText(
      _optionalString(decoded, 'company'),
      field: 'الجهة',
      maxLength: 120,
    );
    final email = _cleanText(
      _optionalString(decoded, 'email'),
      field: 'البريد',
      maxLength: 254,
    );
    if (email.isNotEmpty && !_emailPattern.hasMatch(email)) {
      throw const FormatException('صيغة البريد في بطاقة الاتصال غير صالحة.');
    }
    final phone = _normalizePhone(_optionalString(decoded, 'phone'));

    return ContactCardQrPayload(
      shareId: shareId,
      name: name,
      company: company,
      email: email,
      phone: phone,
      issuedAt: issuedAt,
      expiresAt: expiresAt,
    );
  }

  static String _newShareId() {
    final bytes = List<int>.generate(16, (_) => Random.secure().nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  static String _requiredString(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value is! String) throw FormatException('الحقل $key غير صالح.');
    return value;
  }

  static String _optionalString(Map<String, dynamic> data, String key) {
    final value = data[key];
    if (value == null) return '';
    if (value is! String) throw FormatException('الحقل $key غير صالح.');
    return value;
  }

  static DateTime _parseTime(Object? raw, String field) {
    if (raw is! String) throw FormatException('الحقل $field غير صالح.');
    final value = DateTime.tryParse(raw);
    if (value == null) throw FormatException('الحقل $field غير صالح.');
    return value.toUtc();
  }

  static String _cleanText(
    String input, {
    required String field,
    required int maxLength,
  }) {
    final cleaned = input
        .replaceAll(
          RegExp(
            r'[\u0000-\u001F\u007F\u200E\u200F\u202A-\u202E\u2066-\u2069]',
          ),
          '',
        )
        .trim();
    if (cleaned.length > maxLength) {
      throw FormatException('الحقل $field أطول من المسموح.');
    }
    return cleaned;
  }

  static String _normalizePhone(String input) {
    final digitsNormalized = String.fromCharCodes(
      input.runes.map((rune) {
        if (rune >= 0x0660 && rune <= 0x0669) return rune - 0x0660 + 0x30;
        if (rune >= 0x06F0 && rune <= 0x06F9) return rune - 0x06F0 + 0x30;
        return rune;
      }),
    );
    final phone = digitsNormalized.replaceAll(RegExp(r'[\s().-]'), '').trim();
    if (phone.isEmpty) return '';
    if (!RegExp(r'^\+?[0-9]{5,20}$').hasMatch(phone)) {
      throw const FormatException('صيغة الهاتف في بطاقة الاتصال غير صالحة.');
    }
    return phone.startsWith('00') ? '+${phone.substring(2)}' : phone;
  }
}
