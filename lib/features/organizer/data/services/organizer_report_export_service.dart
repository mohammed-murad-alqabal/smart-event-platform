import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../domain/organizer_report_service.dart';

final class OrganizerReportExportService {
  Future<Directory> _reportsDirectory() async {
    final base = await getApplicationDocumentsDirectory();
    final directory = Directory('${base.path}/reports');
    await directory.create(recursive: true);
    return directory;
  }

  Future<File> exportCsv(OrganizerEventReport report) async {
    final directory = await _reportsDirectory();
    final file = File('${directory.path}/${_stem(report)}.csv');
    await file.writeAsString(report.detailedCsv(), encoding: utf8, flush: true);
    return file;
  }

  Future<File> exportJson(OrganizerEventReport report) async {
    final directory = await _reportsDirectory();
    final file = File('${directory.path}/${_stem(report)}.json');
    final payload = <String, Object?>{
      'report': 'organizer_event_report',
      'event_id': report.eventId,
      'event_title': report.eventTitle,
      'filters': {
        'from_utc': report.filterFrom?.toUtc().toIso8601String(),
        'to_exclusive_utc': report.filterToExclusive?.toUtc().toIso8601String(),
        'ticket_status': report.ticketStatusFilter,
      },
      'sessions': report.sessionCount,
      'registrations': report.registrationCount,
      'attended_participants': report.attendedParticipantCount,
      'attendance_check_ins': report.attendanceCheckInCount,
      'attendance_rate': report.attendanceRate,
      'rating_count': report.ratingCount,
      'average_rating': report.ratingCount == 0 ? null : report.averageRating,
      'rating_distribution': {
        for (final entry in report.ratingDistribution.entries)
          '${entry.key}': entry.value,
      },
      'ticket_status_counts': report.ticketStatusCounts,
      'local_scope': 'SQLite for the current organizer account/device',
      'speaker_rating_basis':
          'Derived from ratings of sessions assigned to the speaker',
      'session_metrics': report.sessionMetrics
          .map(
            (metrics) => {
              'session_id': metrics.sessionId,
              'session_title': metrics.sessionTitle,
              'speaker_id': metrics.speakerId,
              'speaker_name': metrics.speakerName,
              'unique_attendees': metrics.uniqueAttendees,
              'check_ins': metrics.checkInCount,
              'rating_count': metrics.ratingCount,
              'average_rating': metrics.ratingCount == 0
                  ? null
                  : metrics.averageRating,
              'rating_distribution': {
                for (final entry in metrics.ratingDistribution.entries)
                  '${entry.key}': entry.value,
              },
            },
          )
          .toList(),
      'speaker_metrics': report.speakerMetrics
          .map(
            (metrics) => {
              'speaker_id': metrics.speakerId,
              'speaker_name': metrics.speakerName,
              'session_count': metrics.sessionCount,
              'rating_count': metrics.ratingCount,
              'average_rating': metrics.ratingCount == 0
                  ? null
                  : metrics.averageRating,
              'rating_distribution': {
                for (final entry in metrics.ratingDistribution.entries)
                  '${entry.key}': entry.value,
              },
            },
          )
          .toList(),
      'attendees': report.attendees
          .map(
            (attendee) => {
              'name': attendee.name,
              'email': attendee.email,
              'event': attendee.eventTitle,
              'registered_at': attendee.registeredAt.toUtc().toIso8601String(),
              'ticket_status': attendee.ticketStatus ?? 'missing',
              'attended_sessions': attendee.attendedSessions,
            },
          )
          .toList(),
    };
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(payload),
      encoding: utf8,
      flush: true,
    );
    return file;
  }

  Future<File> exportPdf(OrganizerEventReport report) async {
    final directory = await _reportsDirectory();
    final file = File('${directory.path}/${_stem(report)}.pdf');
    final regularFontData = await rootBundle.load(
      'assets/fonts/NotoSansArabic-Regular.ttf',
    );
    final boldFontData = await rootBundle.load(
      'assets/fonts/NotoSansArabic-Bold.ttf',
    );
    final fallbackFontData = await rootBundle.load(
      'assets/fonts/Roboto-Regular.ttf',
    );
    final bytes = await buildPdfBytes(
      report,
      regularFontData: regularFontData,
      boldFontData: boldFontData,
      fallbackFontData: fallbackFontData,
    );
    await file.writeAsBytes(bytes, flush: true);
    return file;
  }

  /// Builds a standalone PDF so font embedding and RTL layout can be tested
  /// without a platform-specific documents directory.
  Future<Uint8List> buildPdfBytes(
    OrganizerEventReport report, {
    required ByteData regularFontData,
    required ByteData boldFontData,
    required ByteData fallbackFontData,
  }) async {
    final regularFont = pw.Font.ttf(regularFontData);
    final boldFont = pw.Font.ttf(boldFontData);
    final fallbackFont = pw.Font.ttf(fallbackFontData);
    final theme = pw.ThemeData.withFont(
      base: regularFont,
      bold: boldFont,
      italic: regularFont,
      boldItalic: boldFont,
      fontFallback: [fallbackFont],
    );
    final document = pw.Document();
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        theme: theme,
        maxPages: 100,
        build: (_) => [
          pw.Header(level: 0, text: 'تقرير الفعالية'),
          pw.Text(
            'اسم الفعالية: ${report.eventTitle}',
            style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 8),
          pw.Text(_filterDescription(report)),
          pw.Text(
            'مصدر البيانات: قاعدة البيانات المحلية لهذا الحساب/الجهاز فقط.',
          ),
          pw.SizedBox(height: 12),
          pw.Header(level: 1, text: 'ملخص الفعالية'),
          pw.TableHelper.fromTextArray(
            headers: const ['المؤشر', 'القيمة'],
            headerDirection: pw.TextDirection.rtl,
            tableDirection: pw.TextDirection.rtl,
            cellAlignments: const {
              0: pw.Alignment.centerRight,
              1: pw.Alignment.centerRight,
            },
            data: [
              ['عدد الجلسات', '${report.sessionCount}'],
              ['التسجيلات', '${report.registrationCount}'],
              ['الحضور الفريد', '${report.attendedParticipantCount}'],
              ['دخول الجلسات', '${report.attendanceCheckInCount}'],
              [
                'نسبة الحضور',
                '${(report.attendanceRate * 100).toStringAsFixed(1)}%',
              ],
              ['عدد التقييمات', '${report.ratingCount}'],
              [
                'متوسط التقييم',
                _average(report.ratingCount, report.averageRating),
              ],
              ['توزيع النجوم', _starDistribution(report.ratingDistribution)],
            ],
          ),
          pw.SizedBox(height: 16),
          pw.Header(level: 1, text: 'حالات التذاكر المخزنة'),
          pw.TableHelper.fromTextArray(
            headers: const ['صادرة', 'مستخدمة', 'منتهية', 'ملغاة', 'بلا حالة'],
            headerDirection: pw.TextDirection.rtl,
            tableDirection: pw.TextDirection.rtl,
            cellAlignments: const {
              0: pw.Alignment.center,
              1: pw.Alignment.center,
              2: pw.Alignment.center,
              3: pw.Alignment.center,
              4: pw.Alignment.center,
            },
            data: [
              [
                '${report.ticketStatusCounts['issued'] ?? 0}',
                '${report.ticketStatusCounts['used'] ?? 0}',
                '${report.ticketStatusCounts['expired'] ?? 0}',
                '${report.ticketStatusCounts['cancelled'] ?? 0}',
                '${report.ticketStatusCounts['missing'] ?? 0}',
              ],
            ],
          ),
          pw.SizedBox(height: 4),
          pw.Text(
            'عداد «منتهية» يعكس الحالة المخزنة ولا يستنتج الانتهاء من الوقت.',
          ),
          pw.SizedBox(height: 16),
          pw.Header(level: 1, text: 'الحضور والتقييم حسب الجلسة'),
          if (report.sessionMetrics.isEmpty)
            pw.Text('لا توجد جلسات مطابقة لعرض المؤشرات.')
          else
            ...report.sessionMetrics.map(_sessionCard),
          pw.SizedBox(height: 8),
          pw.Header(level: 1, text: 'تقييمات المتحدثين'),
          if (report.speakerMetrics.isEmpty)
            pw.Text('لا توجد بيانات متحدثين لهذه الفعالية.')
          else
            ...report.speakerMetrics.map(_speakerCard),
          pw.SizedBox(height: 8),
          pw.Text(
            'متوسط المتحدث مشتق من تقييمات الجلسات المرتبطة به، وليس تقييماً مستقلاً.',
          ),
          pw.SizedBox(height: 16),
          pw.Header(level: 1, text: 'قائمة الحضور'),
          if (report.attendees.isEmpty)
            pw.Text('لا يوجد حضور مطابق للفلاتر المختارة.')
          else
            pw.TableHelper.fromTextArray(
              headers: const [
                'الاسم',
                'البريد الإلكتروني',
                'حالة التذكرة',
                'جلسات حضرها',
              ],
              headerDirection: pw.TextDirection.rtl,
              tableDirection: pw.TextDirection.rtl,
              cellAlignments: const {
                0: pw.Alignment.centerRight,
                1: pw.Alignment.centerRight,
                2: pw.Alignment.center,
                3: pw.Alignment.center,
              },
              cellBuilder: (index, value, _) => index == 1
                  ? pw.Text(
                      value.toString(),
                      textAlign: pw.TextAlign.left,
                      textDirection: pw.TextDirection.ltr,
                    )
                  : null,
              data: report.attendees
                  .map(
                    (item) => [
                      item.name,
                      item.email,
                      _ticketStatusLabel(item.ticketStatus),
                      '${item.attendedSessions}',
                    ],
                  )
                  .toList(),
            ),
        ],
      ),
    );
    return document.save();
  }

  pw.Widget _sessionCard(OrganizerSessionMetrics metrics) => pw.Container(
    width: double.infinity,
    margin: const pw.EdgeInsets.only(bottom: 8),
    padding: const pw.EdgeInsets.all(8),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: PdfColors.grey400),
      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: [
        pw.Text(
          metrics.sessionTitle,
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
        ),
        pw.Text('المتحدث: ${metrics.speakerName ?? 'غير محدد'}'),
        pw.Text(
          'الحضور الفريد: ${metrics.uniqueAttendees} • دخول الجلسة: ${metrics.checkInCount}',
        ),
        pw.Text(
          'عدد التقييمات: ${metrics.ratingCount} • المتوسط: ${_average(metrics.ratingCount, metrics.averageRating)} من 5',
        ),
        pw.Text(
          'توزيع النجوم: ${_starDistribution(metrics.ratingDistribution)}',
        ),
      ],
    ),
  );

  pw.Widget _speakerCard(OrganizerSpeakerMetrics metrics) => pw.Container(
    width: double.infinity,
    margin: const pw.EdgeInsets.only(bottom: 8),
    padding: const pw.EdgeInsets.all(8),
    decoration: pw.BoxDecoration(
      border: pw.Border.all(color: PdfColors.grey400),
      borderRadius: const pw.BorderRadius.all(pw.Radius.circular(4)),
    ),
    child: pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.end,
      children: [
        pw.Text(
          metrics.speakerName,
          style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
        ),
        pw.Text(
          'الجلسات المرتبطة: ${metrics.sessionCount} • عدد التقييمات: ${metrics.ratingCount}',
        ),
        pw.Text(
          'المتوسط: ${_average(metrics.ratingCount, metrics.averageRating)} من 5 • ${_starDistribution(metrics.ratingDistribution)}',
        ),
      ],
    ),
  );

  String _filterDescription(OrganizerEventReport report) {
    final from = report.filterFrom == null
        ? 'بلا حد أدنى'
        : _date(report.filterFrom!);
    final to = report.filterToExclusive == null
        ? 'بلا حد أعلى'
        : _date(report.filterToExclusive!.subtract(const Duration(days: 1)));
    final status = switch (report.ticketStatusFilter) {
      'issued' => 'صادرة',
      'used' => 'مستخدمة',
      'expired' => 'منتهية',
      'cancelled' => 'ملغاة',
      _ => 'كل الحالات',
    };
    return 'فترة التسجيل: $from — $to • حالة التذكرة: $status';
  }

  String _date(DateTime value) {
    final date = value.toUtc();
    return '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  String _ticketStatusLabel(String? status) => switch (status) {
    'issued' => 'صادرة',
    'used' => 'مستخدمة',
    'expired' => 'منتهية',
    'cancelled' => 'ملغاة',
    _ => 'بلا حالة',
  };

  String _average(int count, double average) =>
      count == 0 ? 'لا يوجد تقييم' : average.toStringAsFixed(2);

  String _starDistribution(Map<int, int> distribution) => [
    for (final stars in [5, 4, 3, 2, 1])
      '$stars نجوم: ${distribution[stars] ?? 0}',
  ].join(' • ');

  String _stem(OrganizerEventReport report) {
    final safe = report.eventId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final timestamp = DateTime.now().toUtc().millisecondsSinceEpoch;
    return 'organizer_report_${safe}_$timestamp';
  }
}
