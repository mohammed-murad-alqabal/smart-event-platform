import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../domain/organizer_report_service.dart';

class OrganizerReportsPage extends ConsumerStatefulWidget {
  const OrganizerReportsPage({super.key, this.initialEventId});

  final String? initialEventId;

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
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('التقارير المحلية')),
    body: ref
        .watch(organizerEventsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => EmptyStateView(
            title: 'تعذر تحميل الفعاليات',
            message: _message(error),
            icon: Icons.error_outline,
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
            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                DropdownButtonFormField<String?>(
                  initialValue: selection,
                  decoration: const InputDecoration(labelText: 'اختر الفعالية'),
                  items: events.isEmpty
                      ? const []
                      : events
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
                  decoration: const InputDecoration(labelText: 'حالة التذكرة'),
                  items: const [
                    DropdownMenuItem(value: 'all', child: Text('كل الحالات')),
                    DropdownMenuItem(value: 'issued', child: Text('صادرة')),
                    DropdownMenuItem(value: 'used', child: Text('مستخدمة')),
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
                const SizedBox(height: 16),
                if (selection == null)
                  const EmptyStateView(
                    title: 'اختر فعالية',
                    message: 'ستظهر إحصاءات التسجيل والحضور بعد اختيار فعالية.',
                    icon: Icons.bar_chart_outlined,
                  )
                else
                  ref
                      .watch(
                        organizerEventReportProvider(
                          OrganizerReportFilter(
                            eventId: selection,
                            from: from,
                            to: to == null
                                ? null
                                : DateTime.utc(
                                    to!.year,
                                    to!.month,
                                    to!.day + 1,
                                  ),
                            ticketStatus: ticketStatus,
                          ),
                        ),
                      )
                      .when(
                        loading: () =>
                            const Center(child: CircularProgressIndicator()),
                        error: (error, _) => EmptyStateView(
                          title: 'تعذر إنشاء التقرير',
                          message: _message(error),
                          icon: Icons.error_outline,
                        ),
                        data: (report) => _ReportContent(report: report),
                      ),
              ],
            );
          },
        ),
  );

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

  static String _date(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';

  static String _message(Object error) =>
      error.toString().replaceFirst('Bad state: ', '');
}

class _ReportContent extends StatelessWidget {
  const _ReportContent({required this.report});

  final OrganizerEventReport report;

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
        'تقارير محلية جاهزة',
        style: TextStyle(
          color: AppColors.brand,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
      ),
      const SizedBox(height: 10),
      _ReportPreviewCard(
        title: 'تقرير الحضور الشامل',
        description: 'إحصاءات التسجيل والحضور والمشاركين حسب الفعالية.',
        value: '${report.attendedParticipantCount} حاضر',
        icon: Icons.groups_outlined,
        onPreview: () => _showPreview(
          context,
          'تقرير الحضور الشامل',
          'التسجيلات: ${report.registrationCount}\nالحاضرون: ${report.attendedParticipantCount}\nنسبة الحضور: ${(report.attendanceRate * 100).toStringAsFixed(1)}%',
        ),
      ),
      _ReportPreviewCard(
        title: 'تقرير إشغال القاعات',
        description: 'مؤشر تشغيلي مبني على التسجيلات والسعة المحلية.',
        value: '${report.registrationCount} تسجيل',
        icon: Icons.business_outlined,
        onPreview: () => _showPreview(
          context,
          'تقرير إشغال القاعات',
          'الجلسات المسجلة: ${report.sessionCount}\nالسعة التفصيلية للقاعات تتطلب بيانات القاعات المرتبطة بالجلسات.',
        ),
      ),
      _ReportPreviewCard(
        title: 'تقرير التقييمات',
        description: 'مساحة مخصصة لنتائج تقييم الجلسات المحلية.',
        value: 'ضمن التقرير المحلي',
        icon: Icons.star_outline,
        onPreview: () => _showPreview(
          context,
          'تقرير التقييمات',
          'يُعرض متوسط التقييم عند توفر سجلات التقييم المحلية المرتبطة بالفعالية.',
        ),
      ),
      _ReportPreviewCard(
        title: 'تقرير التبادل الشبكي',
        description: 'ملخص جهات الاتصال المستخرجة والمحفوظة محلياً.',
        value: 'بيانات محلية',
        icon: Icons.qr_code_2_outlined,
        onPreview: () => _showPreview(
          context,
          'تقرير التبادل الشبكي',
          'تظل جهات الاتصال داخل SQLite ولا تُرسل إلى أي خدمة خارجية.',
        ),
      ),
      const SizedBox(height: 12),
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.7,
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
            title: 'الحاضرون',
            value: '${report.attendedParticipantCount}',
            icon: Icons.check_circle_outline,
          ),
          _Metric(
            title: 'نسبة الحضور',
            value: '${(report.attendanceRate * 100).toStringAsFixed(1)}%',
            icon: Icons.percent,
          ),
        ],
      ),
      const SizedBox(height: 20),
      FilledButton.icon(
        onPressed: () => _copy(
          context,
          report.attendeesCsv(),
          'تم نسخ تقرير المشاركين بصيغة CSV.',
        ),
        icon: const Icon(Icons.download_outlined),
        label: const Text('نسخ تقرير المشاركين CSV'),
      ),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: () => _copy(
          context,
          report.summaryCsv(),
          'تم نسخ ملخص الفعالية بصيغة CSV.',
        ),
        icon: const Icon(Icons.summarize_outlined),
        label: const Text('نسخ الملخص CSV'),
      ),
      const SizedBox(height: 12),
      const Text(
        'التصدير المحلي ينسخ CSV إلى الحافظة، ويمكن لصقه في Excel أو Google Sheets.',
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
  static Future<void> _copy(
    BuildContext context,
    String content,
    String message,
  ) async {
    await Clipboard.setData(ClipboardData(text: content));
    if (context.mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));
  }
}

class _AttendanceLog extends ConsumerWidget {
  const _AttendanceLog({required this.eventId});

  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(organizerAttendanceLogProvider(eventId))
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Text(
          error.toString().replaceFirst('Bad state: ', ''),
          style: const TextStyle(color: AppColors.danger),
        ),
        data: (records) => records.isEmpty
            ? const Text(
                'لا توجد عمليات حضور مسجلة بعد.',
                style: TextStyle(color: AppColors.muted),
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
                            '${record.checkedInAt.hour.toString().padLeft(2, '0')}:${record.checkedInAt.minute.toString().padLeft(2, '0')}',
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
