import 'package:flutter/material.dart';

import '../../../../app/app_theme.dart';
import '../../../../app/local_data_scope.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../domain/entities/event.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});
  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  int index = 0;
  @override
  Widget build(BuildContext context) {
    final titles = ['الرئيسية', 'التوصيات', 'جهات الاتصال', 'الملف الشخصي'];
    return Scaffold(appBar: AppBar(title: Text(titles[index]), actions: [IconButton(onPressed: () {}, icon: const Icon(Icons.notifications_none))]), body: Column(children: [const OfflineBanner(), Expanded(child: switch (index) {0 => const _HomeContent(), 1 => const EmptyStateView(title: 'التوصيات المحلية', message: 'ستظهر هنا الجلسات المقترحة من بياناتك المحلية.', icon: Icons.auto_awesome_outlined), 2 => const EmptyStateView(title: 'جهات الاتصال', message: 'لم تتم إضافة جهات اتصال بعد.', icon: Icons.contacts_outlined), _ => const _ProfileContent()})]), bottomNavigationBar: NavigationBar(selectedIndex: index, onDestinationSelected: (value) => setState(() => index = value), destinations: const [NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'الرئيسية'), NavigationDestination(icon: Icon(Icons.auto_awesome_outlined), label: 'التوصيات'), NavigationDestination(icon: Icon(Icons.contacts_outlined), label: 'الاتصالات'), NavigationDestination(icon: Icon(Icons.person_outline), label: 'الملف الشخصي')]));
  }
}

class _HomeContent extends StatelessWidget {
  const _HomeContent();
  @override
  Widget build(BuildContext context) => FutureBuilder<List<Event>>(future: LocalDataScope.of(context).data.listEvents(), builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return const EmptyStateView(title: 'تعذر تحميل الفعاليات', message: 'حدث خطأ أثناء قراءة البيانات المحلية.', icon: Icons.error_outline);
        final events = snapshot.data ?? const <Event>[];
        if (events.isEmpty) return const EmptyStateView(title: 'لا توجد فعاليات', message: 'ستظهر الفعاليات عند توفرها في قاعدة البيانات المحلية.');
        return ListView(padding: const EdgeInsets.all(16), children: [Text('أهلاً بك، محمد', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold)), const SizedBox(height: 6), const Text('اكتشف الفعاليات القادمة وسجّل حضورك بسهولة.'), const SizedBox(height: 20), Text('الفعاليات القادمة', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)), const SizedBox(height: 12), ...events.map((event) => Padding(padding: const EdgeInsets.only(bottom: 12), child: EventCard(event: event, onTap: () => Navigator.pushNamed(context, AppRoutes.eventDetails, arguments: event.id))))]);
      });
}

class _ProfileContent extends StatelessWidget {
  const _ProfileContent();
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(16), children: [const CircleAvatar(radius: 38, backgroundColor: AppColors.brand, child: Icon(Icons.person, color: Colors.white, size: 40)), const SizedBox(height: 12), Text('محمد مراد', textAlign: TextAlign.center, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold)), const Text('مشارك', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)), const SizedBox(height: 24), Card(child: Column(children: [ListTile(leading: const Icon(Icons.confirmation_num_outlined), title: const Text('تذاكري'), trailing: const Icon(Icons.chevron_left), onTap: () => Navigator.pushNamed(context, AppRoutes.myTicket)), const Divider(height: 1), const ListTile(leading: Icon(Icons.settings_outlined), title: Text('الإعدادات'), trailing: Icon(Icons.chevron_left))]))]);
}
