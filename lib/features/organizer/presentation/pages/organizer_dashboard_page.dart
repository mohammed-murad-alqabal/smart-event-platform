import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import 'organizer_attendees_page.dart';
import 'organizer_reports_page.dart';
import '../../../../shared/widgets/ui_components.dart';

class OrganizerDashboardPage extends ConsumerStatefulWidget {
  const OrganizerDashboardPage({super.key});

  @override
  ConsumerState<OrganizerDashboardPage> createState() =>
      _OrganizerDashboardPageState();
}

class _OrganizerDashboardPageState
    extends ConsumerState<OrganizerDashboardPage> {
  int index = 0;

  @override
  Widget build(BuildContext context) {
    final titles = [
      'لوحة التحكم',
      'الفعاليات',
      'المشاركون',
      'التقارير',
      'الإعدادات',
    ];
    return Scaffold(
      appBar: AppBar(title: Text(titles[index])),
      body: Column(
        children: [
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
      bottomNavigationBar: NavigationBar(
        selectedIndex: index,
        onDestinationSelected: (value) => setState(() => index = value),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.dashboard_outlined),
            selectedIcon: Icon(Icons.dashboard),
            label: 'الرئيسية',
          ),
          NavigationDestination(
            icon: Icon(Icons.event_outlined),
            label: 'الفعاليات',
          ),
          NavigationDestination(
            icon: Icon(Icons.people_outline),
            label: 'المشاركون',
          ),
          NavigationDestination(
            icon: Icon(Icons.bar_chart_outlined),
            label: 'التقارير',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: 'الإعدادات',
          ),
        ],
      ),
    );
  }
}

class _DashboardContent extends ConsumerWidget {
  const _DashboardContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(organizerOperationalSummaryProvider)
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyStateView(
          title: 'تعذر تحميل ملخص التشغيل',
          message: _message(error),
          icon: Icons.error_outline,
        ),
        data: (summary) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'مرحباً بك أيها المنظم',
              style: Theme.of(context).textTheme.headlineSmall
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: _MetricCard(
                    title: 'الفعاليات',
                    value: '${summary.totalEvents}',
                    icon: Icons.event_outlined,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MetricCard(
                    title: 'التسجيلات',
                    value: '${summary.totalRegistrations}',
                    icon: Icons.people_outline,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: _MetricCard(
                    title: 'تسجيلات الحضور',
                    value: '${summary.totalCheckIns}',
                    icon: Icons.how_to_reg_outlined,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _MetricCard(
                    title: 'القادمة',
                    value: '${summary.upcomingEvents.length}',
                    icon: Icons.schedule_outlined,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            Text(
              'تنبيهات تشغيلية',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            if (summary.lowCapacityEvents.isEmpty)
              const Card(
                child: ListTile(
                  leading: Icon(
                    Icons.check_circle_outline,
                    color: AppColors.success,
                  ),
                  title: Text('لا توجد فعاليات تقترب من السعة القصوى'),
                ),
              )
            else
              ...summary.lowCapacityEvents.map(
                (event) => Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.warning_amber,
                      color: AppColors.accent,
                    ),
                    title: Text('السعة تقترب من الامتلاء: ${event.title}'),
                    subtitle: Text('السعة الكلية: ${event.capacity} مقعد'),
                  ),
                ),
              ),
            const SizedBox(height: 12),
            Text(
              'الفعاليات القادمة',
              style: Theme.of(context).textTheme.titleLarge
                  ?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            ...summary.upcomingEvents
                .take(3)
                .map(
                  (event) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: EventCard(event: event),
                  ),
                ),
          ],
        ),
      );
}

class _OrganizerEvents extends ConsumerWidget {
  const _OrganizerEvents();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(organizerEventsProvider)
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => EmptyStateView(
          title: 'تعذر تحميل الفعاليات',
          message: _message(error),
          icon: Icons.error_outline,
        ),
        data: (events) => events.isEmpty
            ? const EmptyStateView(
                title: 'لا توجد فعاليات',
                message: 'أضف فعالية جديدة لتظهر هنا.',
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 96),
                children: events
                    .map(
                      (event) => Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Card(
                          child: Column(
                            children: [
                              EventCard(event: event),
                              OverflowBar(
                                children: [
                                  TextButton.icon(
                                    onPressed: () async {
                                      await Navigator.pushNamed(
                                        context,
                                        AppRoutes.createEvent,
                                        arguments: event,
                                      );
                                      ref.invalidate(organizerEventsProvider);
                                    },
                                    icon: const Icon(Icons.edit_outlined),
                                    label: const Text('تعديل'),
                                  ),
                                  TextButton.icon(
                                    onPressed: () => Navigator.pushNamed(
                                      context,
                                      AppRoutes.manageSessions,
                                      arguments: event.id,
                                    ),
                                    icon: const Icon(Icons.schedule_outlined),
                                    label: const Text('الجلسات'),
                                  ),
                                  IconButton(
                                    tooltip: 'حذف',
                                    onPressed: () =>
                                        _delete(context, ref, event.id),
                                    icon: const Icon(Icons.delete_outline),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                    .toList(),
              ),
      );

  Future<void> _delete(
    BuildContext context,
    WidgetRef ref,
    String eventId,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف الفعالية؟'),
        content: const Text('سيتم حذف الفعالية وجلساتها من التخزين المحلي.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(organizerEventControllerProvider.notifier).delete(eventId);
    if (!context.mounted) return;
    final state = ref.read(organizerEventControllerProvider);
    state.whenOrNull(
      error: (error, _) =>
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(_message(error)))),
    );
  }
}

String _message(Object error) =>
    error.toString().replaceFirst('Bad state: ', '');

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.title,
    required this.value,
    required this.icon,
  });
  final String title;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AppColors.accent),
          const SizedBox(height: 8),
          Text(
            value,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          Text(title, style: const TextStyle(color: AppColors.muted)),
        ],
      ),
    ),
  );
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
            ListTile(
              leading: Icon(Icons.wifi_off),
              title: Text('الوضع المحلي'),
              subtitle: Text('تعمل البيانات من SQLite دون اتصال'),
            ),
            Divider(height: 1),
            ListTile(
              leading: Icon(Icons.security_outlined),
              title: Text('الصلاحيات'),
              subtitle: Text('تُفرض ملكية الفعالية على كل عمليات المنظم'),
            ),
          ],
        ),
      ),
    ],
  );
}
