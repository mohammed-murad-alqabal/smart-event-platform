import 'package:flutter/material.dart';

import '../../../../app/app_theme.dart';
import '../../../../app/local_data_scope.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../domain/entities/event.dart';

class EventDetailsPage extends StatefulWidget {
  const EventDetailsPage({super.key, required this.eventId});
  final String eventId;
  @override
  State<EventDetailsPage> createState() => _EventDetailsPageState();
}

class _EventDetailsPageState extends State<EventDetailsPage> {
  bool loading = true;
  bool registering = false;
  Event? event;
  String? error;

  @override
  void initState() { super.initState(); _load(); }

  Future<void> _load() async {
    try {
      final value = await LocalDataScope.of(context).data.events.findById(widget.eventId);
      if (mounted) setState(() { event = value; loading = false; });
    } catch (_) { if (mounted) setState(() { error = 'تعذر قراءة الفعالية المحلية.'; loading = false; }); }
  }

  Future<void> _register() async {
    final value = event;
    if (value == null) return;
    setState(() => registering = true);
    try {
      await LocalDataScope.of(context).data.registerForEvent(eventId: value.id, userId: 'participant-demo');
      if (mounted) setState(() => registering = false);
    } catch (_) { if (mounted) setState(() { registering = false; error = 'تعذر حفظ التسجيل محلياً.'; }); }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (error != null || event == null) return Scaffold(appBar: AppBar(title: const Text('تفاصيل الفعالية')), body: EmptyStateView(title: 'تعذر العرض', message: error ?? 'الفعالية غير موجودة.', icon: Icons.error_outline));
    final value = event!;
    return Scaffold(appBar: AppBar(title: const Text('تفاصيل الفعالية')), body: ListView(padding: const EdgeInsets.all(16), children: [Container(height: 12, decoration: BoxDecoration(color: AppColors.brand, borderRadius: BorderRadius.circular(8))), const SizedBox(height: 20), Text(value.title, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)), const SizedBox(height: 16), _InfoTile(icon: Icons.calendar_month, title: 'التاريخ', value: '${value.startsAt.day}/${value.startsAt.month}/${value.startsAt.year}'), _InfoTile(icon: Icons.location_on, title: 'الموقع', value: value.location), _InfoTile(icon: Icons.people, title: 'السعة', value: '${value.capacity} مقعد'), const SizedBox(height: 20), const Text('عن الفعالية', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)), const SizedBox(height: 8), Text(value.description), const SizedBox(height: 24), OutlinedButton.icon(onPressed: () => Navigator.pushNamed(context, AppRoutes.sessions, arguments: value.id), icon: const Icon(Icons.view_agenda_outlined), label: const Text('عرض البرنامج والجلسات')), const SizedBox(height: 12), ElevatedButton.icon(onPressed: registering ? null : _register, icon: registering ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.how_to_reg), label: Text(registering ? 'جارٍ الحفظ محلياً' : 'التسجيل في الفعالية')), const SizedBox(height: 8), TextButton.icon(onPressed: () => Navigator.pushNamed(context, AppRoutes.myTicket), icon: const Icon(Icons.qr_code_2), label: const Text('فتح تذكرتي'))]));
  }
}

class _InfoTile extends StatelessWidget {
  const _InfoTile({required this.icon, required this.title, required this.value});
  final IconData icon; final String title; final String value;
  @override
  Widget build(BuildContext context) => ListTile(contentPadding: EdgeInsets.zero, leading: CircleAvatar(backgroundColor: AppColors.brand.withValues(alpha: .1), child: Icon(icon, color: AppColors.brand)), title: Text(title, style: const TextStyle(color: AppColors.muted)), subtitle: Text(value, style: const TextStyle(fontWeight: FontWeight.bold)));
}
