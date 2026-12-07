import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../domain/entities/local_report.dart';

final class ReportExportService {
  Future<Directory> _reportsDirectory() async {
    final base = await getApplicationDocumentsDirectory();
    final directory = Directory('${base.path}/reports');
    if (!directory.existsSync()) await directory.create(recursive: true);
    return directory;
  }

  Future<File> exportCsv(LocalEventReport report) async {
    final directory = await _reportsDirectory();
    final file = File('${directory.path}/${_fileStem(report)}.csv');
    await file.writeAsString(_csv(report), encoding: utf8);
    return file;
  }

  Future<File> exportJson(LocalEventReport report) async {
    final directory = await _reportsDirectory();
    final file = File('${directory.path}/${_fileStem(report)}.json');
    final payload = <String, Object?>{
      'report': 'local_event_report',
      ...report.summaryMap(),
    };
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(payload),
      encoding: utf8,
    );
    return file;
  }

  Future<File> exportPdf(LocalEventReport report) async {
    final directory = await _reportsDirectory();
    final file = File('${directory.path}/${_fileStem(report)}.pdf');
    final document = pw.Document();
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (_) => [
          pw.Header(level: 0, text: 'Smart Event Platform - Local Report'),
          pw.Text('Event: ${report.eventTitle}'),
          pw.Text('Status: ${report.status}'),
          pw.SizedBox(height: 12),
          pw.TableHelper.fromTextArray(
            headers: const ['Metric', 'Value'],
            data: [
              ['Sessions', '${report.sessionCount}'],
              ['Registrations', '${report.registrationCount}'],
              ['Attended participants', '${report.attendedParticipantCount}'],
              ['Check-ins', '${report.attendanceCheckInCount}'],
              [
                'Attendance rate',
                '${(report.attendanceRate * 100).toStringAsFixed(1)}%',
              ],
              ['Average rating', report.averageRating.toStringAsFixed(2)],
              ['Rating count', '${report.ratingCount}'],
              ['Remaining capacity', '${report.remainingCapacity}'],
            ],
          ),
          pw.SizedBox(height: 18),
          pw.Header(level: 1, text: 'Attendees'),
          if (report.attendees.isEmpty)
            pw.Text('No attendees match the selected filters.')
          else
            pw.TableHelper.fromTextArray(
              headers: const ['Name', 'Email', 'Ticket', 'Sessions'],
              data: report.attendees
                  .map(
                    (item) => [
                      item.name,
                      item.email,
                      item.ticketStatus,
                      '${item.attendedSessions}',
                    ],
                  )
                  .toList(),
            ),
        ],
      ),
    );
    await file.writeAsBytes(await document.save());
    return file;
  }

  String _csv(LocalEventReport report) {
    final rows = <List<String>>[
      ['metric', 'value'],
      ...report.summaryMap().entries.map(
        (entry) => [entry.key, '${entry.value}'],
      ),
      [],
      [
        'name',
        'email',
        'event',
        'registered_at',
        'ticket_status',
        'attended_sessions',
      ],
      ...report.attendees.map(
        (item) => [
          item.name,
          item.email,
          item.eventTitle,
          item.registeredAt.toIso8601String(),
          item.ticketStatus,
          '${item.attendedSessions}',
        ],
      ),
    ];
    return rows.map((row) => row.map(_escape).join(',')).join('\n');
  }

  String _fileStem(LocalEventReport report) {
    final safe = report.eventId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return 'event_report_${safe}_${report.startsAt.toIso8601String().split('T').first}';
  }

  String _escape(String value) => '"${value.replaceAll('"', '""')}"';
}
