import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../shared/widgets/design_system.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../domain/organizer_report_service.dart';

class OrganizerReportsPage extends ConsumerStatefulWidget {
  const OrganizerReportsPage({
    super.key,
    this.initialEventId,
    this.embedded = false,
  });

  final String? initialEventId;
  final bool embedded;

  @override
  ConsumerState<OrganizerReportsPage> createState() =>
      _OrganizerReportsPageState();
}

class _OrganizerReportsPageState extends ConsumerState<OrganizerReportsPage> {
  String? selectedEventId;
  String ticketStatus = 'all';
  DateTime? from;
  DateTime? to;

  @override
  void initState() {
    super.initState();
    selectedEventId = widget.initialEventId;
  }

  @override
  Widget build(BuildContext context) {
    final content = Directionality(
      textDirection: TextDirection.rtl,
      child: _content(),
    );
    if (widget.embedded) return content;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              const DesignHeader(title: 'التقارير', organizer: true),
              const OfflineBanner(),
              Expanded(child: content),
            ],
          ),
        ),
        bottomNavigationBar: DesignBottomNav(
          selectedIndex: 3,
          organizer: true,
          onTap: _navigateFromBottomNav,
        ),
      ),
    );
  }

  Widget _content() => ref
      .watch(organizerEventsProvider)
      .when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(
          message: _message(error),
          onRetry: () => ref.invalidate(organizerEventsProvider),
        ),
        data: (events) {
          final selection = events.any((event) => event.id == selectedEventId)
              ? selectedEventId
              : null;
          if (selection != selectedEventId) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) setState(() => selectedEventId = selection);
            });
          }
          if (events.isEmpty) {
            return const EmptyStateView(
              title: 'لا توجد فعاليات',
              message: 'أنشئ فعالية محلية قبل إنشاء تقرير.',
              icon: Icons.event_busy_outlined,
            );
          }

          return ListView(
            key: const Key('organizer-reports-scroll'),
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
            children: [
              const DesignSectionTitle('تصدير التقارير المحلية'),
              const SizedBox(height: 12),
              DropdownButtonFormField<String?>(
                initialValue: selection,
                decoration: const InputDecoration(
                  labelText: 'اختر الفعالية',
                  prefixIcon: Icon(Icons.event_outlined),
                ),
                items: events
                    .map(
                      (event) => DropdownMenuItem<String?>(
                        value: event.id,
                        child: Text(event.title),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() => selectedEventId = value),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: ticketStatus,
                decoration: const InputDecoration(
                  labelText: 'حالة التذكرة',
                  prefixIcon: Icon(Icons.confirmation_number_outlined),
                ),
                items: const [
                  DropdownMenuItem(value: 'all', child: Text('كل الحالات')),
                  DropdownMenuItem(value: 'issued', child: Text('صادرة')),
                  DropdownMenuItem(value: 'used', child: Text('مستخدمة')),
                  DropdownMenuItem(value: 'expired', child: Text('منتهية')),
                  DropdownMenuItem(value: 'cancelled', child: Text('ملغاة')),
                ],
                onChanged: (value) =>
                    setState(() => ticketStatus = value ?? 'all'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(isFrom: true),
                      icon: const Icon(Icons.date_range_outlined),
                      label: Text(from == null ? 'من تاريخ' : _date(from!)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(isFrom: false),
                      icon: const Icon(Icons.event_outlined),
                      label: Text(to == null ? 'إلى تاريخ' : _date(to!)),
                    ),
                  ),
                ],
              ),
              if (from != null || to != null)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    onPressed: () => setState(() {
                      from = null;
                      to = null;
                    }),
                    child: const Text('مسح الفترة'),
                  ),
                ),
              const Padding(
                padding: EdgeInsets.only(top: 4),
                child: Text(
                  'الفترة حسب تاريخ التسجيل، وحالة التذكرة؛ ويؤثر الفلتران في جميع أرقام التقرير.',
                  style: TextStyle(color: AppColors.muted),
                ),
              ),
              const SizedBox(height: 16),
              if (selection == null)
                const EmptyStateView(
                  title: 'اختر فعالية',
                  message: 'ستظهر إحصاءات التسجيل والحضور بعد اختيار فعالية.',
                  icon: Icons.bar_chart_outlined,
                )
              else
                _reportForSelection(selection),
            ],
          );
        },
      );

  Widget _reportForSelection(String selection) {
    final filter = OrganizerReportFilter(
      eventId: selection,
      from: from,
      to: to == null ? null : DateTime.utc(to!.year, to!.month, to!.day + 1),
      ticketStatus: ticketStatus,
    );
    return ref
        .watch(organizerEventReportProvider(filter))
        .when(
          loading: () =>
              const LoadingView(message: 'جاري إنشاء التقرير من SQLite...'),
          error: (error, _) => ErrorView(
            message: _message(error),
            onRetry: () => ref.invalidate(organizerEventReportProvider(filter)),
          ),
          data: (report) => _ReportContent(
            report: report,
            onExport: (format) => _export(context, report, format),
          ),
        );
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDate: (isFrom ? from : to) ?? DateTime.now(),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isFrom) {
        from = DateTime.utc(picked.year, picked.month, picked.day);
      } else {
        to = DateTime.utc(picked.year, picked.month, picked.day);
      }
    });
  }

  Future<void> _export(
    BuildContext context,
    OrganizerEventReport report,
    String format,
  ) async {
    try {
      final exporter = _OrganizerReportFileExporter();
      final file = switch (format) {
        'csv' => await exporter.exportCsv(report),
        'json' => await exporter.exportJson(report),
        _ => await exporter.exportPdf(report),
      };
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم حفظ ملف $format محلياً: ${file.path}')),
      );
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر التصدير: ${_message(error)}')),
      );
    }
  }

  void _navigateFromBottomNav(int value) {
    final route = switch (value) {
      0 => AppRoutes.organizer,
      1 => AppRoutes.organizer,
      2 => AppRoutes.attendees,
      4 => AppRoutes.settings,
      _ => null,
    };
    if (route != null) Navigator.pushReplacementNamed(context, route);
  }

  static String _date(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';

  static String _message(Object error) =>
      error.toString().replaceFirst('Bad state: ', '');
}

class _ReportContent extends StatelessWidget {
  const _ReportContent({required this.report, required this.onExport});

  final OrganizerEventReport report;
  final ValueChanged<String> onExport;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        report.eventTitle,
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 12),
      const Text(
        'بيانات محلية قابلة للتصدير',
        style: TextStyle(
          color: AppColors.brand,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 10),
      _ReportPreviewCard(
        title: 'تقرير الحضور الشامل',
        description: 'إحصاءات التسجيل والحضور من سجلات SQLite الحالية.',
        value:
            '${report.attendedParticipantCount} حاضر من ${report.registrationCount} تسجيل',
        icon: Icons.groups_outlined,
        onPreview: () => _showPreview(
          context,
          'تقرير الحضور الشامل',
          'التسجيلات: ${report.registrationCount}\nالحاضرون: ${report.attendedParticipantCount}\nعمليات الدخول: ${report.attendanceCheckInCount}\nنسبة الحضور: ${(report.attendanceRate * 100).toStringAsFixed(1)}%',
        ),
      ),
      _ReportPreviewCard(
        title: 'تقرير الجلسات والتسجيلات',
        description: 'عدد الجلسات والتسجيلات المطابقة للفلاتر الحالية.',
        value:
            '${report.sessionCount} جلسات • ${report.registrationCount} تسجيل',
        icon: Icons.schedule_outlined,
        onPreview: () => _showPreview(
          context,
          'تقرير الجلسات والتسجيلات',
          'الجلسات: ${report.sessionCount}\nالتسجيلات: ${report.registrationCount}',
        ),
      ),
      _ReportPreviewCard(
        title: 'تقرير إشغال القاعات',
        description: 'غير متاح في نموذج تقرير المنظم الحالي؛ لم تُقرأ بيانات قاعات تفصيلية.',
        value: 'لا توجد بيانات قاعات',
        icon: Icons.business_outlined,
        onPreview: () => _showPreview(
          context,
          'تقرير إشغال القاعات',
          'لا يمكن حساب إشغال القاعات من البيانات المتاحة في هذا التقرير دون اختلاق نسبة أو سعة.',
        ),
      ),
      _ReportPreviewCard(
        title: 'تقييمات الجلسات والمتحدثين',
        description: 'متوسطات الجلسات؛ ومتوسط المتحدث مشتق من جلساته المرتبطة.',
        value: report.ratingCount == 0
            ? 'لا توجد تقييمات محلية'
            : '${report.averageRating.toStringAsFixed(1)} من 5 • ${report.ratingCount} تقييم',
        icon: Icons.star_outline,
        onPreview: () => _showPreview(
          context,
          'توزيع تقييمات الجلسات',
          report.ratingCount == 0
              ? 'لا توجد تقييمات محلية للفعالية المحددة.'
              : 'عدد التقييمات: ${report.ratingCount}\nالمتوسط: ${report.averageRating.toStringAsFixed(2)} من 5\n${_starDistributionLabel(report.ratingDistribution)}',
        ),
      ),
      const SizedBox(height: 12),
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.35,
        children: [
          _Metric(
            title: 'التسجيلات',
            value: '${report.registrationCount}',
            icon: Icons.people_outline,
          ),
          _Metric(
            title: 'الجلسات',
            value: '${report.sessionCount}',
            icon: Icons.schedule_outlined,
          ),
          _Metric(
            title: 'الحضور الفريد',
            value: '${report.attendedParticipantCount}',
            icon: Icons.check_circle_outline,
          ),
          _Metric(
            title: 'دخول الجلسات',
            value: '${report.attendanceCheckInCount}',
            icon: Icons.login_outlined,
          ),
          _Metric(
            title: 'نسبة الحضور',
            value: '${(report.attendanceRate * 100).toStringAsFixed(1)}%',
            icon: Icons.percent,
          ),
          _Metric(
            title: 'متوسط التقييم',
            value: report.ratingCount == 0
                ? '—'
                : report.averageRating.toStringAsFixed(1),
            icon: Icons.star_outline,
          ),
        ],
      ),
      const SizedBox(height: 18),
      const Text(
        'الحضور والتقييم حسب الجلسة',
        style: TextStyle(
          color: AppColors.brand,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 8),
      if (report.sessionMetrics.isEmpty)
        const EmptyStateView(
          title: 'لا توجد جلسات',
          message: 'لا تتوفر جلسات محلية لهذه الفعالية بعد.',
          icon: Icons.event_busy_outlined,
        )
      else
        ...report.sessionMetrics.map(_SessionMetricsCard.new),
      if (report.speakerMetrics.isNotEmpty) ...[
        const SizedBox(height: 16),
        const Text(
          'تقييمات المتحدثين (مشتقة من جلساتهم)',
          style: TextStyle(
            color: AppColors.brand,
            fontSize: 18,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 8),
        ...report.speakerMetrics.map(_SpeakerMetricsCard.new),
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 4),
          child: Text(
            'هذا متوسط تقييم الجلسات المرتبطة بالمتحدث، وليس تقييماً مباشراً مستقلاً له.',
            style: TextStyle(color: AppColors.muted),
          ),
        ),
      ],
      const SizedBox(height: 16),
      const Text(
        'حالات التذاكر المحلية',
        style: TextStyle(
          color: AppColors.brand,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 4,
        children: [
          _TicketStatusChip('صادرة', report.ticketStatusCounts['issued'] ?? 0),
          _TicketStatusChip('مستخدمة', report.ticketStatusCounts['used'] ?? 0),
          _TicketStatusChip(
            'منتهية',
            report.ticketStatusCounts['expired'] ?? 0,
          ),
          _TicketStatusChip(
            'ملغاة',
            report.ticketStatusCounts['cancelled'] ?? 0,
          ),
          if ((report.ticketStatusCounts['missing'] ?? 0) > 0)
            _TicketStatusChip(
              'بلا تذكرة',
              report.ticketStatusCounts['missing'] ?? 0,
            ),
        ],
      ),
      const SizedBox(height: 4),
      const Text(
        '«منتهية» تعكس الحالة المخزنة؛ لا يستنتج التطبيق الانتهاء من الوقت.',
        style: TextStyle(color: AppColors.muted),
      ),
      const SizedBox(height: 8),
      const Text(
        'الأرقام من SQLite المحلية لهذا الحساب/الجهاز ولا تمثل إجمالياً سحابياً شاملاً.',
        style: TextStyle(color: AppColors.muted),
      ),
      const SizedBox(height: 20),
      const Text(
        'تصدير الملف',
        style: TextStyle(
          color: AppColors.brand,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 8),
      FilledButton.icon(
        onPressed: () => onExport('pdf'),
        icon: const Icon(Icons.picture_as_pdf_outlined),
        label: const Text('تصدير PDF فعلي'),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => onExport('csv'),
              icon: const Icon(Icons.table_chart_outlined),
              label: const Text('CSV'),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton.icon(
              onPressed: () => onExport('json'),
              icon: const Icon(Icons.data_object_outlined),
              label: const Text('JSON'),
            ),
          ),
        ],
      ),
      const SizedBox(height: 8),
      const Text(
        'تظهر رسالة النجاح ومسار الملف بعد اكتمال الكتابة الفعلية. لا يتم تسمية CSV ملف Excel.',
        style: TextStyle(color: AppColors.muted),
      ),
      const SizedBox(height: 20),
      Text(
        'سجل الحضور التفصيلي',
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 8),
      _AttendanceLog(eventId: report.eventId),
    ],
  );

  static Future<void> _showPreview(
    BuildContext context,
    String title,
    String content,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(content),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('إغلاق'),
          ),
        ],
      ),
    );
  }
}

class _SessionMetricsCard extends StatelessWidget {
  const _SessionMetricsCard(this.metrics);

  final OrganizerSessionMetrics metrics;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            metrics.sessionTitle,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          if (metrics.speakerName != null)
            Text('المتحدث: ${metrics.speakerName}'),
          const SizedBox(height: 4),
          Text(
            'الحضور الفريد: ${metrics.uniqueAttendees}  •  دخول الجلسة: ${metrics.checkInCount}',
          ),
          Text(
            metrics.ratingCount == 0
                ? 'التقييمات: لا توجد'
                : 'متوسط التقييم: ${metrics.averageRating.toStringAsFixed(1)} من 5 (${metrics.ratingCount})',
          ),
          if (metrics.ratingCount > 0)
            Text(_starDistributionLabel(metrics.ratingDistribution)),
        ],
      ),
    ),
  );
}

class _SpeakerMetricsCard extends StatelessWidget {
  const _SpeakerMetricsCard(this.metrics);

  final OrganizerSpeakerMetrics metrics;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const Icon(Icons.record_voice_over_outlined),
      title: Text(metrics.speakerName),
      subtitle: Text(
        metrics.ratingCount == 0
            ? '${metrics.sessionCount} جلسة مرتبطة • لا توجد تقييمات بعد'
            : '${metrics.sessionCount} جلسة مرتبطة • ${metrics.averageRating.toStringAsFixed(1)} من 5 (${metrics.ratingCount} تقييم)',
      ),
    ),
  );
}

class _TicketStatusChip extends StatelessWidget {
  const _TicketStatusChip(this.label, this.count);

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) =>
      Chip(label: Text('$label: $count'), visualDensity: VisualDensity.compact);
}

String _starDistributionLabel(Map<int, int> distribution) => [
  for (final stars in [5, 4, 3, 2, 1]) '$stars★ ${distribution[stars] ?? 0}',
].join('  •  ');

class _OrganizerReportFileExporter {
  Future<Directory> _reportsDirectory() async {
    final base = await getApplicationDocumentsDirectory();
    final directory = Directory('${base.path}/reports');
    await directory.create(recursive: true);
    return directory;
  }

  Future<File> exportCsv(OrganizerEventReport report) async {
    final directory = await _reportsDirectory();
    final file = File('${directory.path}/${_stem(report)}.csv');
    await file.writeAsString(report.attendeesCsv(), encoding: utf8);
    return file;
  }

  Future<File> exportJson(OrganizerEventReport report) async {
    final directory = await _reportsDirectory();
    final file = File('${directory.path}/${_stem(report)}.json');
    final payload = <String, Object?>{
      'report': 'organizer_event_report',
      'event_id': report.eventId,
      'event_title': report.eventTitle,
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
              'registered_at': attendee.registeredAt.toIso8601String(),
              'ticket_status': attendee.ticketStatus ?? 'missing',
              'attended_sessions': attendee.attendedSessions,
            },
          )
          .toList(),
    };
    await file.writeAsString(
      const JsonEncoder.withIndent('  ').convert(payload),
      encoding: utf8,
    );
    return file;
  }

  Future<File> exportPdf(OrganizerEventReport report) async {
    final directory = await _reportsDirectory();
    final file = File('${directory.path}/${_stem(report)}.pdf');
    final document = pw.Document();
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (_) => [
          pw.Header(level: 0, text: 'Smart Event Platform - Organizer Report'),
          pw.Text('Event: ${report.eventTitle}'),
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
              ['Ratings', '${report.ratingCount}'],
              [
                'Average rating',
                report.ratingCount == 0
                    ? 'N/A'
                    : report.averageRating.toStringAsFixed(2),
              ],
            ],
          ),
          pw.SizedBox(height: 18),
          pw.Header(level: 1, text: 'Stored ticket statuses (local data)'),
          pw.TableHelper.fromTextArray(
            headers: const ['Issued', 'Used', 'Expired', 'Cancelled'],
            data: [
              [
                '${report.ticketStatusCounts['issued'] ?? 0}',
                '${report.ticketStatusCounts['used'] ?? 0}',
                '${report.ticketStatusCounts['expired'] ?? 0}',
                '${report.ticketStatusCounts['cancelled'] ?? 0}',
              ],
            ],
          ),
          pw.SizedBox(height: 18),
          pw.Header(level: 1, text: 'Session attendance and ratings'),
          if (report.sessionMetrics.isEmpty)
            pw.Text('No session metrics are available for this event.')
          else
            pw.TableHelper.fromTextArray(
              headers: const [
                'Session',
                'Speaker',
                'Unique attendees',
                'Check-ins',
                'Ratings',
                'Average',
              ],
              data: report.sessionMetrics
                  .map(
                    (metrics) => [
                      metrics.sessionTitle,
                      metrics.speakerName ?? 'N/A',
                      '${metrics.uniqueAttendees}',
                      '${metrics.checkInCount}',
                      '${metrics.ratingCount}',
                      metrics.ratingCount == 0
                          ? 'N/A'
                          : metrics.averageRating.toStringAsFixed(2),
                    ],
                  )
                  .toList(),
            ),
          pw.SizedBox(height: 8),
          pw.Text(
            'Speaker averages are derived from linked session ratings. Expired counts reflect stored status only. Data is local to this account/device.',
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
                      item.ticketStatus ?? 'missing',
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

  String _stem(OrganizerEventReport report) {
    final safe = report.eventId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    final timestamp = DateTime.now().toUtc().millisecondsSinceEpoch;
    return 'organizer_report_${safe}_$timestamp';
  }
}

class _ReportPreviewCard extends StatelessWidget {
  const _ReportPreviewCard({
    required this.title,
    required this.description,
    required this.value,
    required this.icon,
    required this.onPreview,
  });

  final String title;
  final String description;
  final String value;
  final IconData icon;
  final VoidCallback onPreview;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      leading: Icon(icon, color: AppColors.brand, size: 32),
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
      subtitle: Text('$description\n$value'),
      isThreeLine: true,
      trailing: OutlinedButton(
        onPressed: onPreview,
        child: const Text('معاينة'),
      ),
    ),
  );
}

class _AttendanceLog extends ConsumerWidget {
  const _AttendanceLog({required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(organizerAttendanceLogProvider(eventId))
      .when(
        loading: () => const LoadingView(message: 'جاري قراءة سجل الحضور...'),
        error: (error, _) => ErrorView(
          message: _message(error),
          onRetry: () =>
              ref.invalidate(organizerAttendanceLogProvider(eventId)),
        ),
        data: (records) => records.isEmpty
            ? const EmptyStateView(
                title: 'لا توجد عمليات حضور',
                message: 'لم تُسجّل عمليات دخول لهذه الفعالية بعد.',
                icon: Icons.fact_check_outlined,
              )
            : Column(
                children: records
                    .map(
                      (record) => Card(
                        child: ListTile(
                          leading: const Icon(
                            Icons.check_circle,
                            color: AppColors.success,
                          ),
                          title: Text(record.userName),
                          subtitle: Text(
                            '${record.sessionTitle}\n${record.email}',
                          ),
                          isThreeLine: true,
                          trailing: Text(
                            '${record.checkedInAt.toLocal().hour.toString().padLeft(2, '0')}:${record.checkedInAt.toLocal().minute.toString().padLeft(2, '0')}',
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
      );
}

class _Metric extends StatelessWidget {
  const _Metric({required this.title, required this.value, required this.icon});

  final String title;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.accent, size: 20),
          const Spacer(),
          Text(
            value,
            style: Theme.of(context).textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          Text(title, style: const TextStyle(color: AppColors.muted)),
        ],
      ),
    ),
  );
}

String _message(Object error) =>
    error.toString().replaceFirst('Bad state: ', '');
