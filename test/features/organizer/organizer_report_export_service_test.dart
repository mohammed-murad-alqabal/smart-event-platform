import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../../lib/features/organizer/data/services/organizer_report_export_service.dart';
import '../../../lib/features/organizer/domain/organizer_management_service.dart';
import '../../../lib/features/organizer/domain/organizer_report_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final report = OrganizerEventReport(
    eventId: 'event-fr10',
    eventTitle: 'فعالية، اختبار التقارير',
    sessionCount: 1,
    registrationCount: 1,
    attendedParticipantCount: 1,
    attendanceCheckInCount: 1,
    attendees: [
      OrganizerAttendee(
        userId: 'participant-fr10',
        name: 'اسم، "مقتبس"',
        email: 'person@example.test',
        eventId: 'event-fr10',
        eventTitle: 'فعالية، اختبار التقارير',
        registeredAt: DateTime.utc(2026, 5, 1, 9),
        ticketStatus: 'used',
        attendedSessions: 1,
      ),
    ],
    filterFrom: DateTime.utc(2026, 5, 1),
    filterToExclusive: DateTime.utc(2026, 5, 2),
    ticketStatusFilter: 'used',
    ratingCount: 2,
    averageRating: 4.5,
    ratingDistribution: const {1: 0, 2: 0, 3: 0, 4: 1, 5: 1},
    ticketStatusCounts: const {
      'issued': 0,
      'used': 1,
      'expired': 0,
      'cancelled': 0,
      'missing': 0,
    },
    sessionMetrics: const [
      OrganizerSessionMetrics(
        sessionId: 'session-fr10',
        sessionTitle: 'الجلسة الافتتاحية',
        speakerId: 'speaker-fr10',
        speakerName: 'د. ليلى الحربي',
        uniqueAttendees: 1,
        checkInCount: 1,
        ratingCount: 2,
        averageRating: 4.5,
        ratingDistribution: {1: 0, 2: 0, 3: 0, 4: 1, 5: 1},
      ),
    ],
    speakerMetrics: const [
      OrganizerSpeakerMetrics(
        speakerId: 'speaker-fr10',
        speakerName: 'د. ليلى الحربي',
        sessionCount: 1,
        ratingCount: 2,
        averageRating: 4.5,
        ratingDistribution: {1: 0, 2: 0, 3: 0, 4: 1, 5: 1},
      ),
    ],
  );

  test('ينشئ CSV تفصيلياً ببنية مستطيلة وترميز UTF-8 BOM', () {
    final csv = report.detailedCsv();
    expect(csv.codeUnitAt(0), 0xFEFF);
    final rows = csv.substring(1).split('\r\n');
    expect(rows.first, contains('"record_type"'));
    expect(rows.first, contains('"session_id"'));
    expect(rows.first, contains('"attendee_email"'));
    expect(
      rows.every((row) => row.split(',').length == 23),
      isTrue,
      reason: 'يجب أن تحمل كل سجلات CSV العدد نفسه من الأعمدة.',
    );
    expect(
      csv,
      contains(
        '"session","event-fr10","فعالية، اختبار التقارير","ratings_by_session"',
      ),
    );
    expect(csv, contains('"session-fr10","الجلسة الافتتاحية"'));
    expect(csv, contains('"average_rating","4.50"'));
    expect(
      csv,
      contains(
        '"speaker","event-fr10","فعالية، اختبار التقارير","linked_session_count"',
      ),
    );
    expect(csv, contains('"speaker-fr10","د. ليلى الحربي"'));
    expect(csv, contains('"اسم، ""مقتبس""","person@example.test"'));
    expect(
      csv,
      contains('"filter_to_exclusive_utc","2026-05-02T00:00:00.000Z"'),
    );
    expect(csv, contains('SQLite المحلية لهذا الحساب/الجهاز'));
  });

  test('يحيّد بادئات الصيغ في القيم النصية غير الموثوقة في CSV', () {
    final untrustedReport = OrganizerEventReport(
      eventId: 'event-untrusted',
      eventTitle: '=HYPERLINK("https://evil.test","open")',
      sessionCount: 0,
      registrationCount: 1,
      attendedParticipantCount: 0,
      attendanceCheckInCount: 0,
      attendees: [
        OrganizerAttendee(
          userId: 'participant-untrusted',
          name: '@SUM(1,1)',
          email: 'person@example.test',
          eventId: 'event-untrusted',
          eventTitle: '=HYPERLINK("https://evil.test","open")',
          registeredAt: DateTime.utc(2026, 5, 1),
          ticketStatus: 'issued',
          attendedSessions: 0,
        ),
      ],
    );
    final csv = untrustedReport.detailedCsv();
    final eventFormulaIndex = csv.indexOf('=HYPERLINK(');
    final nameFormulaIndex = csv.indexOf('@SUM(');

    expect(eventFormulaIndex, greaterThan(0));
    expect(csv[eventFormulaIndex - 1], "'");
    expect(nameFormulaIndex, greaterThan(0));
    expect(csv[nameFormulaIndex - 1], "'");
  });

  test(
    'يتضمن asset bundle الخطوط ويشغّل Arabic shaping في الاختبارات',
    () async {
      expect(const bool.fromEnvironment('use_arabic'), isTrue);
      for (final asset in const [
        'assets/fonts/NotoSansArabic-Regular.ttf',
        'assets/fonts/NotoSansArabic-Bold.ttf',
        'assets/fonts/Roboto-Regular.ttf',
      ]) {
        final fontData = await rootBundle.load(asset);
        expect(fontData.lengthInBytes, greaterThan(1000), reason: asset);
      }
    },
  );

  test('يبني PDF صالحاً مع خط عربي مضمن واتجاه RTL', () async {
    final regularFontData = ByteData.sublistView(
      await File('assets/fonts/NotoSansArabic-Regular.ttf').readAsBytes(),
    );
    final boldFontData = ByteData.sublistView(
      await File('assets/fonts/NotoSansArabic-Bold.ttf').readAsBytes(),
    );
    final fallbackFontData = ByteData.sublistView(
      await File('assets/fonts/Roboto-Regular.ttf').readAsBytes(),
    );
    final bytes = await OrganizerReportExportService().buildPdfBytes(
      report,
      regularFontData: regularFontData,
      boldFontData: boldFontData,
      fallbackFontData: fallbackFontData,
    );

    expect(bytes.length, greaterThan(10000));
    expect(utf8.decode(bytes.take(5).toList(), allowMalformed: true), '%PDF-');

    if (Platform.environment['KEEP_FR10_TEST_PDF'] == '1') {
      await File('${Directory.systemTemp.path}/fr10-arabic-report.pdf')
          .writeAsBytes(bytes, flush: true);
    }
  });
}
