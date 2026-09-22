import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../shared/widgets/ui_components.dart';

class EventDetailsPage extends ConsumerWidget {
  const EventDetailsPage({super.key, required this.eventId});
  final String eventId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final eventState = ref.watch(eventProvider(eventId));
    final registration = ref.watch(registrationControllerProvider(eventId));
    return Scaffold(
      appBar: AppBar(title: const Text('تفاصيل الفعالية')),
      body: eventState.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const EmptyStateView(title: 'تعذر العرض', message: 'حدث خطأ أثناء قراءة الفعالية المحلية.', icon: Icons.error_outline),
        data: (event) => event == null ? const EmptyStateView(title: 'الفعالية غير موجودة', message: 'لم يتم العثور على سجل محلي مطابق.') : ListView(padding: const EdgeInsets.all(16), children: [
          Container(height: 12, decoration: BoxDecoration(color: AppColors.brand, borderRadius: BorderRadius.circular(8))),
          const SizedBox(height: 20),
          Text(event.title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          _InfoTile(icon: Icons.calendar_month, title: 'التاريخ', value: '${event.startsAt.day}/${event.startsAt.month}/${event.startsAt.year}'),
          _InfoTile(icon: Icons.location_on, title: 'الموقع', value: event.location),
          _InfoTile(icon: Icons.people, title: 'السعة', value: '${event.capacity} مقعد'),
          const SizedBox(height: 20),
          const Text('عن الفعالية', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(event.description),
          const SizedBox(height: 24),
          OutlinedButton.icon(onPressed: () => Navigator.pushNamed(context, AppRoutes.sessions, arguments: event.id), icon: const Icon(Icons.view_agenda_outlined), label: const Text('عرض البرنامج والجلسات')),
          const SizedBox(height: 12),
          registration.when(data: (ticket) => ElevatedButton.icon(onPressed: ticket != null ? null : () => ref.read(registrationControllerProvider(eventId).notifier).register(), icon: Icon(ticket != null ? Icons.check : Icons.how_to_reg), label: Text(ticket != null ? 'تم التسجيل محلياً' : 'التسجيل في الفعالية')), loading: () => const SizedBox(height: 52, child: Center(child: CircularProgressIndicator())), error: (_, __) => ElevatedButton.icon(onPressed: () => ref.read(registrationControllerProvider(eventId).notifier).register(), icon: const Icon(Icons.refresh), label: const Text('إعادة محاولة التسجيل'))),
          if (registration.hasError) const Padding(padding: EdgeInsets.only(top: 8), child: Text('تعذر حفظ التسجيل محلياً.', style: TextStyle(color: AppColors.danger))),
          const SizedBox(height: 8),
          TextButton.icon(onPressed: () => Navigator.pushNamed(context, AppRoutes.myTicket), icon: const Icon(Icons.qr_code_2), label: const Text('فتح تذكرتي')),
        ]),
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({required this.icon, required this.title, required this.value});
  final IconData icon; final String title; final String value;
  @override
  Widget build(BuildContext context) => ListTile(contentPadding: EdgeInsets.zero, leading: CircleAvatar(backgroundColor: AppColors.brand.withValues(alpha: .1), child: Icon(icon, color: AppColors.brand)), title: Text(title, style: const TextStyle(color: AppColors.muted)), subtitle: Text(value, style: const TextStyle(fontWeight: FontWeight.bold)));
}
