import 'package:flutter/material.dart';

import '../../../../app/app_models.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';

class EventDetailsPage extends StatefulWidget {
  const EventDetailsPage({super.key, required this.event});
  final DemoEvent event;
  @override
  State<EventDetailsPage> createState() => _EventDetailsPageState();
}

class _EventDetailsPageState extends State<EventDetailsPage> {
  bool registered = false;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('تفاصيل الفعالية')),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Container(height: 12, decoration: BoxDecoration(color: Color(widget.event.color), borderRadius: BorderRadius.circular(8))),
          const SizedBox(height: 20),
          Text(widget.event.title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
          const SizedBox(height: 16),
          _InfoTile(icon: Icons.calendar_month, title: 'التاريخ', value: widget.event.date),
          _InfoTile(icon: Icons.location_on, title: 'الموقع', value: widget.event.location),
          _InfoTile(icon: Icons.people, title: 'السعة الحالية', value: widget.event.attendees),
          const SizedBox(height: 20),
          const Text('عن الفعالية', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          const Text('تجربة معرفية تجمع المهتمين والخبراء في جلسات عملية وحوارات متخصصة. تعمل بيانات التسجيل والتذكرة محلياً حتى عند انقطاع الاتصال.'),
          const SizedBox(height: 24),
          OutlinedButton.icon(onPressed: () => Navigator.pushNamed(context, AppRoutes.sessions), icon: const Icon(Icons.view_agenda_outlined), label: const Text('عرض البرنامج والجلسات')),
          const SizedBox(height: 12),
          ElevatedButton.icon(onPressed: registered ? null : () => setState(() => registered = true), icon: Icon(registered ? Icons.check : Icons.how_to_reg), label: Text(registered ? 'تم التسجيل محلياً' : 'التسجيل في الفعالية')),
          if (registered) ...[
            const SizedBox(height: 12),
            TextButton.icon(onPressed: () => Navigator.pushNamed(context, AppRoutes.myTicket), icon: const Icon(Icons.qr_code_2), label: const Text('فتح تذكرتي')),
          ],
        ]),
      );
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({required this.icon, required this.title, required this.value});
  final IconData icon;
  final String title;
  final String value;
  @override
  Widget build(BuildContext context) => ListTile(contentPadding: EdgeInsets.zero, leading: CircleAvatar(backgroundColor: AppColors.brand.withValues(alpha: .1), child: Icon(icon, color: AppColors.brand)), title: Text(title, style: const TextStyle(color: AppColors.muted)), subtitle: Text(value, style: const TextStyle(fontWeight: FontWeight.bold)));
}
