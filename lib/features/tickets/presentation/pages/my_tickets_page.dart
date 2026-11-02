import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../../events/domain/entities/event.dart';
import '../../data/models/ticket_model.dart';

class MyTicketsPage extends ConsumerWidget {
  const MyTicketsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(title: const Text('تذاكري')),
    body: ref
        .watch(currentTicketsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (_, __) => const EmptyStateView(
            title: 'تعذر تحميل التذاكر',
            message: 'حدث خطأ أثناء قراءة التذاكر المحلية.',
            icon: Icons.error_outline,
          ),
          data: (tickets) => tickets.isEmpty
              ? const EmptyStateView(
                  title: 'لا توجد تذاكر',
                  message: 'سجّل في فعالية لتصدر تذكرتك المحلية.',
                  icon: Icons.confirmation_num_outlined,
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    ...tickets.map(
                      (ticket) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: ref
                            .watch(ticketEventProvider(ticket))
                            .when(
                              loading: () => const Card(
                                child: Padding(
                                  padding: EdgeInsets.all(24),
                                  child: Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                ),
                              ),
                              error: (_, __) => _TicketCard(ticket: ticket),
                              data: (event) =>
                                  _TicketCard(ticket: ticket, event: event),
                            ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    const _AttendanceHistory(),
                  ],
                ),
        ),
  );
}

class _TicketCard extends ConsumerWidget {
  const _TicketCard({required this.ticket, this.event});

  final TicketModel ticket;
  final Event? event;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isIssued = ticket.status == 'issued';
    final color = isIssued ? AppColors.success : AppColors.muted;
    final userName = ref.watch(currentUserProvider).valueOrNull?.name;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            Row(
              children: [
                const CircleAvatar(
                  backgroundColor: AppColors.brand,
                  child: Icon(Icons.event, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        event?.title ?? 'تذكرة محلية',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        event?.location ?? 'بيانات الفعالية غير متاحة',
                        style: const TextStyle(color: AppColors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (userName != null) ...[
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.person_outline,
                  color: AppColors.brand,
                ),
                title: const Text('المشارك'),
                subtitle: Text(userName),
              ),
            ],
            if (event != null)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.calendar_month_outlined,
                  color: AppColors.brand,
                ),
                title: const Text('موعد الفعالية'),
                subtitle: Text(_eventDate(event!.startsAt)),
              ),
            const SizedBox(height: 18),
            if (isIssued)
              Container(
                width: 190,
                height: 190,
                color: Colors.white,
                padding: const EdgeInsets.all(8),
                child: QrImageView(
                  data:
                      'smart-event://ticket?nonce=${Uri.encodeComponent(ticket.qrNonce)}',
                  version: QrVersions.auto,
                  size: 168,
                  backgroundColor: Colors.white,
                ),
              ),
            const SizedBox(height: 12),
            Text(
              isIssued
                  ? 'التذكرة صالحة للتحقق المحلي'
                  : 'التذكرة ${_statusLabel(ticket.status)}',
              style: TextStyle(color: color, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            Text(
              'رقم التذكرة: ${ticket.id}',
              style: const TextStyle(color: AppColors.muted),
            ),
            if (isIssued)
              const Text(
                'يتم التحقق من الرمز محلياً عند الدخول',
                style: TextStyle(color: AppColors.muted),
              ),
            if (event != null)
              TextButton.icon(
                onPressed: () => Navigator.pushNamed(
                  context,
                  AppRoutes.eventDetails,
                  arguments: event!.id,
                ),
                icon: const Icon(Icons.event_outlined),
                label: const Text('تفاصيل الفعالية'),
              ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () async {
                try {
                  final file = await ref
                      .read(ticketPdfServiceProvider)
                      .export(ticket: ticket, event: event);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          'تم حفظ التذكرة PDF محلياً: ${file.path}',
                        ),
                      ),
                    );
                  }
                } catch (error) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('تعذر تصدير التذكرة: $error')),
                    );
                  }
                }
              },
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('تصدير التذكرة PDF'),
            ),
          ],
        ),
      ),
    );
  }

  static String _statusLabel(String status) => switch (status) {
    'cancelled' => 'ملغاة',
    'used' => 'مستخدمة',
    'expired' => 'منتهية',
    _ => status,
  };

  static String _eventDate(DateTime value) =>
      '${value.day}/${value.month}/${value.year} • ${value.hour.toString().padLeft(2, '0')}:${value.minute.toString().padLeft(2, '0')}';
}

class _AttendanceHistory extends ConsumerWidget {
  const _AttendanceHistory();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        'سجل حضوري',
        style: Theme.of(context).textTheme.titleLarge
            ?.copyWith(fontWeight: FontWeight.bold),
      ),
      const SizedBox(height: 8),
      ref
          .watch(participantAttendanceProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, __) => const Text('تعذر تحميل سجل الحضور.'),
            data: (records) => records.isEmpty
                ? const Text(
                    'لم يتم تسجيل حضور بعد.',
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
                              title: Text(record.eventTitle),
                              subtitle: Text(record.sessionTitle),
                              trailing: Text(
                                '${record.checkedInAt.day}/${record.checkedInAt.month}\n${record.checkedInAt.hour.toString().padLeft(2, '0')}:${record.checkedInAt.minute.toString().padLeft(2, '0')}',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        )
                        .toList(),
                  ),
          ),
    ],
  );
}
