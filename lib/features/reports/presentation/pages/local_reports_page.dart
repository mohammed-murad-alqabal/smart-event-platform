import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../domain/entities/local_report.dart';

class LocalReportsPage extends ConsumerStatefulWidget {
  const LocalReportsPage({super.key});

  @override
  ConsumerState<LocalReportsPage> createState() => _LocalReportsPageState();
}

class _LocalReportsPageState extends ConsumerState<LocalReportsPage> {
  String? eventId;
  String status = 'all';
  DateTime? from;
  DateTime? to;

  ReportFilter get filter =>
      ReportFilter(eventId: eventId, from: from, to: to, status: status);

  @override
  Widget build(BuildContext context) {
    final events = ref.watch(reportsEventsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('التقارير المحلية')),
      body: events.when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: _message(error)),
        data: (items) => _content(context, items),
      ),
    );
  }

  Widget _content(BuildContext context, List<dynamic> events) {
    final selected = events.where((event) => event.id == eventId).firstOrNull;
    if (eventId != null && selected == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) setState(() => eventId = null);
      });
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const OfflineBanner(),
        const SizedBox(height: 12),
        Text('نطاق التقرير', style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 8),
        DropdownButtonFormField<String?>(
          initialValue: selected?.id,
          decoration: const InputDecoration(labelText: 'الفعالية'),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('كل الفعاليات'),
            ),
            ...events.map(
              (event) => DropdownMenuItem<String?>(
                value: event.id,
                child: Text(event.title),
              ),
            ),
          ],
          onChanged: (value) => setState(() => eventId = value),
        ),
        const SizedBox(height: 10),
        DropdownButtonFormField<String>(
          initialValue: status,
          decoration: const InputDecoration(labelText: 'حالة التذكرة'),
          items: const [
            DropdownMenuItem(value: 'all', child: Text('كل الحالات')),
            DropdownMenuItem(value: 'issued', child: Text('صادرة')),
            DropdownMenuItem(value: 'used', child: Text('مستخدمة')),
            DropdownMenuItem(value: 'cancelled', child: Text('ملغاة')),
          ],
          onChanged: (value) => setState(() => status = value ?? 'all'),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pickDate(true),
                icon: const Icon(Icons.date_range),
                label: Text(from == null ? 'من تاريخ' : _date(from!)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pickDate(false),
                icon: const Icon(Icons.event),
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
        const SizedBox(height: 18),
        if (eventId == null)
          _SummaryCard(filter: filter)
        else
          _EventReportCard(eventId: eventId!, filter: filter),
      ],
    );
  }

  Future<void> _pickDate(bool isFrom) async {
    final picked = await showDatePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
      initialDate: (isFrom ? from : to) ?? DateTime.now(),
    );
    if (picked == null || !mounted) return;
    setState(() {
      final value = DateTime.utc(picked.year, picked.month, picked.day);
      if (isFrom)
        from = value;
      else
        to = value.add(const Duration(days: 1));
    });
  }

  static String _date(DateTime value) =>
      '${value.day.toString().padLeft(2, '0')}/${value.month.toString().padLeft(2, '0')}/${value.year}';
  static String _message(Object error) =>
      error.toString().replaceFirst('Bad state: ', '');
}

class _SummaryCard extends ConsumerWidget {
  const _SummaryCard({required this.filter});
  final ReportFilter filter;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(localReportsSummaryProvider(filter))
      .when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: error.toString()),
        data: (summary) => Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'ملخص جميع الفعاليات',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 14),
                _MetricGrid(
                  items: [
                    ('الفعاليات', '${summary.totalEvents}', Icons.event),
                    (
                      'التسجيلات',
                      '${summary.totalRegistrations}',
                      Icons.people,
                    ),
                    (
                      'الحاضرون',
                      '${summary.totalAttendedParticipants}',
                      Icons.check_circle,
                    ),
                    (
                      'نسبة الحضور',
                      '${(summary.attendanceRate * 100).toStringAsFixed(1)}%',
                      Icons.percent,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                ...summary.events.map(
                  (row) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(row.title),
                    subtitle: Text(
                      '${row.registrations} تسجيل • ${row.attendedParticipants} حاضر',
                    ),
                    trailing: Text(
                      '${(row.attendanceRate * 100).toStringAsFixed(0)}%',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _EventReportCard extends ConsumerWidget {
  const _EventReportCard({required this.eventId, required this.filter});
  final String eventId;
  final ReportFilter filter;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(
        localEventReportProvider(ReportQuery(eventId: eventId, filter: filter)),
      )
      .when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(message: error.toString()),
        data: (report) => Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  report.eventTitle,
                  style: Theme.of(context).textTheme.titleLarge
                      ?.copyWith(fontWeight: FontWeight.bold),
                ),
                Text('الحالة: ${_statusLabel(report.status)}'),
                const SizedBox(height: 14),
                _MetricGrid(
                  items: [
                    ('التسجيلات', '${report.registrationCount}', Icons.people),
                    ('الجلسات', '${report.sessionCount}', Icons.schedule),
                    (
                      'الحضور',
                      '${report.attendedParticipantCount}',
                      Icons.check_circle,
                    ),
                    (
                      'نسبة الحضور',
                      '${(report.attendanceRate * 100).toStringAsFixed(1)}%',
                      Icons.percent,
                    ),
                    (
                      'متوسط التقييم',
                      report.averageRating.toStringAsFixed(2),
                      Icons.star,
                    ),
                    (
                      'المقاعد المتبقية',
                      '${report.remainingCapacity}',
                      Icons.event_seat,
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _ExportButton(
                      label: 'CSV',
                      icon: Icons.table_chart,
                      onPressed: () => _export(context, ref, report, 'csv'),
                    ),
                    _ExportButton(
                      label: 'JSON',
                      icon: Icons.data_object,
                      onPressed: () => _export(context, ref, report, 'json'),
                    ),
                    _ExportButton(
                      label: 'PDF',
                      icon: Icons.picture_as_pdf,
                      onPressed: () => _export(context, ref, report, 'pdf'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'المشاركون المطابقون للفلاتر',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                ...report.attendees.map(
                  (item) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      item.attended ? Icons.check_circle : Icons.person_outline,
                      color: item.attended
                          ? AppColors.success
                          : AppColors.muted,
                    ),
                    title: Text(item.name),
                    subtitle: Text(
                      '${item.email} • ${item.ticketStatus} • ${item.attendedSessions} حضور',
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Future<void> _export(
    BuildContext context,
    WidgetRef ref,
    LocalEventReport report,
    String type,
  ) async {
    try {
      final service = ref.read(reportExportServiceProvider);
      final file = switch (type) {
        'csv' => await service.exportCsv(report),
        'json' => await service.exportJson(report),
        _ => await service.exportPdf(report),
      };
      if (context.mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تم حفظ الملف محلياً: ${file.path}')),
        );
    } catch (error) {
      if (context.mounted)
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذر التصدير: $error')));
    }
  }
}

class _MetricGrid extends StatelessWidget {
  const _MetricGrid({required this.items});
  final List<(String, String, IconData)> items;
  @override
  Widget build(BuildContext context) => GridView.count(
    crossAxisCount: 2,
    shrinkWrap: true,
    physics: const NeverScrollableScrollPhysics(),
    crossAxisSpacing: 8,
    mainAxisSpacing: 8,
    childAspectRatio: 1.8,
    children: items
        .map(
          (item) => Card(
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(item.$3, color: AppColors.accent, size: 19),
                  const Spacer(),
                  Text(
                    item.$2,
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  Text(item.$1, style: const TextStyle(color: AppColors.muted)),
                ],
              ),
            ),
          ),
        )
        .toList(),
  );
}

class _ExportButton extends StatelessWidget {
  const _ExportButton({
    required this.label,
    required this.icon,
    required this.onPressed,
  });
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onPressed,
    icon: Icon(icon),
    label: Text('تصدير $label'),
  );
}

String _statusLabel(String status) => switch (status) {
  'draft' => 'مسودة',
  'active' => 'نشطة',
  'completed' => 'مكتملة',
  'archived' => 'مؤرشفة',
  _ => status,
};

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
