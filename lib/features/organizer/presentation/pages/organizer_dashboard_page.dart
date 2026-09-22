import 'package:flutter/material.dart';

import '../../../../app/app_theme.dart';
import '../../../../app/local_data_scope.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../../events/domain/entities/event.dart';

class OrganizerDashboardPage extends StatefulWidget {
  const OrganizerDashboardPage({super.key});
  @override
  State<OrganizerDashboardPage> createState() => _OrganizerDashboardPageState();
}

class _OrganizerDashboardPageState extends State<OrganizerDashboardPage> {
  int index = 0;
  @override
  Widget build(BuildContext context) {
    final titles = ['لوحة التحكم', 'الفعاليات', 'المشاركون', 'التقارير', 'الإعدادات'];
    return Scaffold(appBar: AppBar(title: Text(titles[index])), body: Column(children: [const OfflineBanner(), Expanded(child: switch (index) {0 => const _DashboardContent(), 1 => const _OrganizerEvents(), 2 => const EmptyStateView(title: 'المشاركون', message: 'ستظهر هنا قوائم المسجلين من SQLite.', icon: Icons.people_outline), 3 => const EmptyStateView(title: 'التقارير المحلية', message: 'يمكنك إنشاء تقارير بعد توفر بيانات الحضور.', icon: Icons.bar_chart_outlined), _ => const _SettingsContent()})]), bottomNavigationBar: NavigationBar(selectedIndex: index, onDestinationSelected: (value) => setState(() => index = value), destinations: const [NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'الرئيسية'), NavigationDestination(icon: Icon(Icons.event_outlined), label: 'الفعاليات'), NavigationDestination(icon: Icon(Icons.people_outline), label: 'المشاركون'), NavigationDestination(icon: Icon(Icons.bar_chart_outlined), label: 'التقارير'), NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'الإعدادات')]));
  }
}

class _DashboardContent extends StatelessWidget {
  const _DashboardContent();
  @override
  Widget build(BuildContext context) => FutureBuilder<List<Event>>(future: LocalDataScope.of(context).data.listEvents(organizerId: 'organizer-demo'), builder: (context, snapshot) { if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator()); final events = snapshot.data ?? const <Event>[]; return ListView(padding: const EdgeInsets.all(16), children: [Text('مرحباً بك أيها المنظم', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)), const SizedBox(height: 20), const Row(children: [Expanded(child: _MetricCard(title: 'الفعاليات', value: '3', icon: Icons.event_outlined)), SizedBox(width: 10), Expanded(child: _MetricCard(title: 'الحالة', value: 'محلي', icon: Icons.wifi_off))]), const SizedBox(height: 24), Text('فعالياتك', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)), const SizedBox(height: 12), ...events.take(2).map((event) => Padding(padding: const EdgeInsets.only(bottom: 12), child: EventCard(event: event))) ]); });
}

class _OrganizerEvents extends StatelessWidget {
  const _OrganizerEvents();
  @override
  Widget build(BuildContext context) => FutureBuilder<List<Event>>(future: LocalDataScope.of(context).data.listEvents(organizerId: 'organizer-demo'), builder: (context, snapshot) { if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator()); final events = snapshot.data ?? const <Event>[]; if (events.isEmpty) return const EmptyStateView(title: 'لا توجد فعاليات', message: 'أضف فعالية جديدة لتظهر هنا.'); return ListView(padding: const EdgeInsets.all(16), children: events.map((event) => Padding(padding: const EdgeInsets.only(bottom: 12), child: EventCard(event: event))).toList()); });
}

class _MetricCard extends StatelessWidget { const _MetricCard({required this.title, required this.value, required this.icon}); final String title, value; final IconData icon; @override Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, color: AppColors.accent), const SizedBox(height: 8), Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)), Text(title, style: const TextStyle(color: AppColors.muted))]))); }
class _SettingsContent extends StatelessWidget { const _SettingsContent(); @override Widget build(BuildContext context) => const ListView(padding: EdgeInsets.all(16), children: [Card(child: Column(children: [ListTile(leading: Icon(Icons.wifi_off), title: Text('الوضع المحلي'), subtitle: Text('تعمل البيانات من SQLite دون اتصال')), Divider(height: 1), ListTile(leading: Icon(Icons.notifications_none), title: Text('تنبيهات الجلسات'), trailing: Switch(value: true, onChanged: null))]))]); }
