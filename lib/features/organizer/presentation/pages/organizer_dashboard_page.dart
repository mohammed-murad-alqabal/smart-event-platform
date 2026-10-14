import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../shared/widgets/design_system.dart';
import '../../../../shared/widgets/ui_components.dart';
import 'organizer_attendees_page.dart';
import 'organizer_reports_page.dart';

class OrganizerDashboardPage extends ConsumerStatefulWidget {
  const OrganizerDashboardPage({super.key});

  @override
  ConsumerState<OrganizerDashboardPage> createState() => _OrganizerDashboardPageState();
}

class _OrganizerDashboardPageState extends ConsumerState<OrganizerDashboardPage> {
  int index = 0;

  @override
  Widget build(BuildContext context) {
    final titles = ['لوحة التحكم', 'الفعاليات', 'المشاركون', 'التقارير', 'الإعدادات'];
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            DesignHeader(title: titles[index], organizer: true),
            const OfflineBanner(),
            Expanded(
              child: switch (index) {
                0 => const _DashboardContent(),
                1 => const _OrganizerEvents(),
                2 => const OrganizerAttendeesPage(),
                3 => const OrganizerReportsPage(),
                _ => const _SettingsContent(),
              },
            ),
          ],
        ),
      ),
      floatingActionButton: index == 1
          ? FloatingActionButton.extended(
              onPressed: () async {
                await Navigator.pushNamed(context, AppRoutes.createEvent);
                if (mounted) ref.invalidate(organizerEventsProvider);
              },
              icon: const Icon(Icons.add),
              label: const Text('فعالية جديدة'),
            )
          : null,
      bottomNavigationBar: DesignBottomNav(
        selectedIndex: index,
        organizer: true,
        onTap: (value) => setState(() => index = value),
      ),
    );
  }
}

class _DashboardContent extends ConsumerWidget {
  const _DashboardContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(organizerOperationalSummaryProvider).when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyStateView(title: 'تعذر تحميل ملخص التشغيل', message: _message(error), icon: Icons.error_outline),
        data: (summary) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 96),
          children: [
            Text('إحصائيات مباشرة', style: Theme.of(context).textTheme.titleLarge?.copyWith(color: AppColors.brand, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Row(
              children: [
                _MetricCard(value: '${summary.totalCheckIns}', label: 'الحضور', icon: Icons.groups_rounded),
                const SizedBox(width: 10),
                _MetricCard(value: '${summary.totalRegistrations}', label: 'التسجيلات', icon: Icons.how_to_reg_outlined, color: AppColors.accent),
                const SizedBox(width: 10),
                _MetricCard(value: '${summary.totalEvents}', label: 'الفعاليات', icon: Icons.event_outlined),
              ],
            ),
            const SizedBox(height: 18),
            _CapacityOverview(summary: summary),
            const SizedBox(height: 18),
            _OperationalChart(events: summary.upcomingEvents),
            const SizedBox(height: 18),
            Text('تنبيهات تشغيلية', style: Theme.of(context).textTheme.titleLarge?.copyWith(color: AppColors.brand, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            if (summary.lowCapacityEvents.isEmpty)
              const Card(
                child: ListTile(
                  leading: Icon(Icons.check_circle_outline, color: AppColors.success),
                  title: Text('لا توجد فعاليات تقترب من السعة القصوى'),
                  subtitle: Text('يتم فحص البيانات المحلية عند فتح لوحة التحكم.'),
                ),
              )
            else
              ...summary.lowCapacityEvents.map(
                (event) => Card(
                  child: ListTile(
                    leading: const Icon(Icons.warning_amber, color: AppColors.accent),
                    title: Text('السعة تقترب من الامتلاء: ${event.title}'),
                    subtitle: Text('السعة الكلية: ${event.capacity} مقعد'),
                  ),
                ),
              ),
            const SizedBox(height: 18),
            Text('الفعاليات القادمة', style: Theme.of(context).textTheme.titleLarge?.copyWith(color: AppColors.brand, fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            if (summary.upcomingEvents.isEmpty)
              const EmptyStateView(title: 'لا توجد فعاليات قادمة', message: 'أنشئ فعالية جديدة لتظهر في لوحة التشغيل.'),
            ...summary.upcomingEvents.take(3).map((event) => Padding(padding: const EdgeInsets.only(bottom: 10), child: EventCard(event: event))),
          ],
        ),
      );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({required this.value, required this.label, required this.icon, this.color = AppColors.brand});
  final String value;
  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
            child: Column(
              children: [
                Icon(icon, color: color, size: 27),
                const SizedBox(height: 6),
                Text(value, style: TextStyle(color: color, fontSize: 23, fontWeight: FontWeight.w800)),
                Text(label, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
              ],
            ),
          ),
        ),
      );
}

class _CapacityOverview extends StatelessWidget {
  const _CapacityOverview({required this.summary});
  final dynamic summary;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              const Icon(Icons.meeting_room_outlined, color: AppColors.accent, size: 34),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('حالة التشغيل المحلي', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text('${summary.upcomingEvents.length} فعاليات نشطة أو قادمة ضمن نطاق المنظم', style: const TextStyle(color: AppColors.muted)),
                  ],
                ),
              ),
              const StatusPill(label: 'محلي', color: AppColors.success, icon: Icons.storage_outlined),
            ],
          ),
        ),
      );
}

class _OperationalChart extends StatelessWidget {
  const _OperationalChart({required this.events});
  final List<dynamic> events;

  @override
  Widget build(BuildContext context) {
    final maxCapacity = events.fold<int>(0, (max, event) => event.capacity > max ? event.capacity : max);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('مؤشر سعة الفعاليات القادمة', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)),
            const SizedBox(height: 16),
            if (events.isEmpty)
              const Text('لا توجد بيانات كافية للرسم المحلي.', style: TextStyle(color: AppColors.muted))
            else
              SizedBox(
                height: 150,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: events.take(5).map((event) {
                    final ratio = maxCapacity == 0 ? 0.0 : event.capacity / maxCapacity;
                    return Expanded(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 5),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text('${event.capacity}', style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.brand)),
                            const SizedBox(height: 5),
                            Flexible(
                              child: FractionallySizedBox(
                                heightFactor: ratio.clamp(.12, 1.0),
                                widthFactor: .55,
                                alignment: Alignment.bottomCenter,
                                child: Container(decoration: BoxDecoration(color: AppColors.brand, borderRadius: BorderRadius.circular(8))),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(event.title, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _OrganizerEvents extends ConsumerWidget {
  const _OrganizerEvents();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(organizerEventsProvider).when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyStateView(title: 'تعذر تحميل الفعاليات', message: _message(error), icon: Icons.error_outline),
        data: (events) => events.isEmpty
            ? const EmptyStateView(title: 'لا توجد فعاليات', message: 'أضف فعالية جديدة لتظهر هنا.')
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 96),
                children: events
                    .map((event) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Card(
                            child: Column(
                              children: [
                                EventCard(event: event),
                                OverflowBar(
                                  children: [
                                    TextButton.icon(
                                      onPressed: () async {
                                        await Navigator.pushNamed(context, AppRoutes.createEvent, arguments: event);
                                        ref.invalidate(organizerEventsProvider);
                                      },
                                      icon: const Icon(Icons.edit_outlined),
                                      label: const Text('تعديل'),
                                    ),
                                    TextButton.icon(
                                      onPressed: () => Navigator.pushNamed(context, AppRoutes.manageSessions, arguments: event.id),
                                      icon: const Icon(Icons.schedule_outlined),
                                      label: const Text('الجلسات'),
                                    ),
                                    IconButton(tooltip: 'حذف', onPressed: () => _delete(context, ref, event.id), icon: const Icon(Icons.delete_outline)),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ))
                    .toList(),
              ),
      );

  Future<void> _delete(BuildContext context, WidgetRef ref, String eventId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الفعالية؟'),
        content: const Text('سيتم حذف الفعالية وجلساتها من التخزين المحلي.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('حذف')),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(organizerEventControllerProvider.notifier).delete(eventId);
    if (!context.mounted) return;
    final state = ref.read(organizerEventControllerProvider);
    state.whenOrNull(error: (error, _) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(_message(error)))));
  }
}

class _SettingsContent extends StatelessWidget {
  const _SettingsContent();

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Column(
              children: const [
                ListTile(leading: Icon(Icons.wifi_off), title: Text('الوضع المحلي'), subtitle: Text('تعمل البيانات من SQLite دون اتصال')),
                Divider(height: 1),
                ListTile(leading: Icon(Icons.security_outlined), title: Text('الصلاحيات'), subtitle: Text('تُفرض ملكية الفعالية على كل عمليات المنظم')),
              ],
            ),
          ),
        ],
      );
}

String _message(Object error) => error.toString().replaceFirst('Bad state: ', '');
