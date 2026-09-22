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
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(appBar: AppBar(title: const Text('تذاكري')), body: ref.watch(currentTicketProvider).when(loading: () => const Center(child: CircularProgressIndicator()), error: (_, __) => const EmptyStateView(title: 'تعذر تحميل التذكرة', message: 'حدث خطأ أثناء قراءة التذاكر المحلية.', icon: Icons.error_outline), data: (ticket) {
    if (ticket == null) return const EmptyStateView(title: 'لا توجد تذاكر', message: 'سجّل في فعالية لتصدر تذكرتك المحلية.', icon: Icons.confirmation_num_outlined);
    return ref.watch(ticketEventProvider(ticket)).when(loading: () => const Center(child: CircularProgressIndicator()), error: (_, __) => _TicketCard(ticket: ticket), data: (event) => _TicketCard(ticket: ticket, event: event));
  }));
}

class _TicketCard extends StatelessWidget {
  const _TicketCard({required this.ticket, this.event});
  final TicketModel ticket;
  final Event? event;
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [Card(child: Padding(padding: const EdgeInsets.all(20), child: Column(children: [Row(children: [const CircleAvatar(backgroundColor: AppColors.brand, child: Icon(Icons.event, color: Colors.white)), const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(event?.title ?? 'تذكرة محلية', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)), Text(event?.location ?? 'بيانات الفعالية غير متاحة', style: const TextStyle(color: AppColors.muted))]))]), const SizedBox(height: 22), Container(width: 190, height: 190, color: Colors.white, padding: const EdgeInsets.all(8), child: const Center(child: Icon(Icons.qr_code_2, size: 168, color: Colors.black))), const SizedBox(height: 12), Text(ticket.status == 'issued' ? 'التذكرة صالحة' : 'حالة التذكرة: ${ticket.status}', style: const TextStyle(color: AppColors.success, fontWeight: FontWeight.bold)), const SizedBox(height: 4), const Text('يتم التحقق من الرمز محلياً عند الدخول', style: TextStyle(color: AppColors.muted))])))]);
}
