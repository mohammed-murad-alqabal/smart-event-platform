import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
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
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: tickets.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 12),
                  itemBuilder: (context, index) => ref
                      .watch(ticketEventProvider(tickets[index]))
                      .when(
                        loading: () => const Card(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: Center(child: CircularProgressIndicator()),
                          ),
                        ),
                        error: (_, __) => _TicketCard(ticket: tickets[index]),
                        data: (event) =>
                            _TicketCard(ticket: tickets[index], event: event),
                      ),
                ),
        ),
  );
}

class _TicketCard extends StatelessWidget {
  const _TicketCard({required this.ticket, this.event});

  final TicketModel ticket;
  final Event? event;

  @override
  Widget build(BuildContext context) {
    final isIssued = ticket.status == 'issued';
    final color = isIssued ? AppColors.success : AppColors.muted;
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
            const SizedBox(height: 18),
            if (isIssued)
              Container(
                width: 190,
                height: 190,
                color: Colors.white,
                padding: const EdgeInsets.all(8),
                child: const Center(
                  child: Icon(Icons.qr_code_2, size: 168, color: Colors.black),
                ),
              ),
            const SizedBox(height: 12),
            Text(
              isIssued
                  ? 'التذكرة صالحة'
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
}
