import 'package:flutter/material.dart';

import '../../../../app/app_models.dart';
import '../../../../app/app_theme.dart';
import '../../../../shared/widgets/ui_components.dart';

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
    return Scaffold(
      appBar: AppBar(title: Text(titles[index]), actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.notifications_none))]),
      body: Column(children: [const OfflineBanner(), Expanded(child: switch (index) {
        0 => const _DashboardContent(),
        1 => ListView(padding: const EdgeInsets.all(16), children: demoEvents.map((event) => Padding(padding: const EdgeInsets.only(bottom: 12), child: EventCard(event: event))).toList()),
        2 => const EmptyStateView(title: 'المشاركون', message: 'ستظهر هنا قوائم المسجلين والحضور بعد ربط المستودع المحلي.', icon: Icons.people_outline),
        3 => const EmptyStateView(title: 'التقارير المحلية', message: 'يمكنك إنشاء تقارير الحضور والتقييمات بعد توفر بيانات الفعالية.', icon: Icons.bar_chart_outlined),
        _ => const _SettingsContent(),
      })]),
      bottomNavigationBar: NavigationBar(selectedIndex: index, onDestinationSelected: (value) => setState(() => index = value), destinations: const [
        NavigationDestination(icon: Icon(Icons.dashboard_outlined), selectedIcon: Icon(Icons.dashboard), label: 'الرئيسية'),
        NavigationDestination(icon: Icon(Icons.event_outlined), label: 'الفعاليات'),
        NavigationDestination(icon: Icon(Icons.people_outline), label: 'المشاركون'),
        NavigationDestination(icon: Icon(Icons.bar_chart_outlined), label: 'التقارير'),
        NavigationDestination(icon: Icon(Icons.settings_outlined), label: 'الإعدادات'),
      ]),
    );
  }
}

class _DashboardContent extends StatelessWidget {
  const _DashboardContent();
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        Text('مرحباً بك أيها المنظم', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)),
        const SizedBox(height: 6), const Text('تابع أداء فعالياتك وبيانات الحضور محلياً.'), const SizedBox(height: 20),
        const Row(children: [Expanded(child: _MetricCard(title: 'المسجلون', value: '285', icon: Icons.people_outline)), SizedBox(width: 10), Expanded(child: _MetricCard(title: 'نسبة الحضور', value: '83%', icon: Icons.how_to_reg))]),
        const SizedBox(height: 10), const Row(children: [Expanded(child: _MetricCard(title: 'الجلسات', value: '12', icon: Icons.view_agenda_outlined)), SizedBox(width: 10), Expanded(child: _MetricCard(title: 'متوسط التقييم', value: '4.6', icon: Icons.star_outline))]),
        const SizedBox(height: 24), Text('فعالياتك', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)), const SizedBox(height: 12),
        ...demoEvents.take(2).map((event) => Padding(padding: const EdgeInsets.only(bottom: 12), child: EventCard(event: event))),
      ]);
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.title, required this.value, required this.icon});
  final String title;
  final String value;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Icon(icon, color: AppColors.accent), const SizedBox(height: 8), Text(value, style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)), Text(title, style: const TextStyle(color: AppColors.muted))])));
}

class _SettingsContent extends StatelessWidget {
  const _SettingsContent();
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: Column(children: const [ListTile(leading: Icon(Icons.wifi_off), title: Text('الوضع المحلي'), subtitle: Text('تعمل البيانات من SQLite دون اتصال')), Divider(height: 1), ListTile(leading: Icon(Icons.notifications_none), title: Text('تنبيهات الجلسات'), trailing: Switch(value: true, onChanged: null))])),
      ]);
}
