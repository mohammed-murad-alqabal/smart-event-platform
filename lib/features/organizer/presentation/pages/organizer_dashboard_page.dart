import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../shared/widgets/design_system.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../domain/organizer_report_service.dart';
import 'organizer_attendees_page.dart';
import 'organizer_reports_page.dart';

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
    final user = ref.watch(currentUserProvider).valueOrNull;
    const titles = [
      'لوحة التحكم',
      'الفعاليات',
      'المشاركون',
      'التقارير',
      'الإعدادات',
    ];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              DesignHeader(
                title: titles[index],
                organizer: true,
                roleLabel: user?.role == 'admin' ? 'مدير' : 'منظم',
              ),
              const OfflineBanner(),
              Expanded(
                child: switch (index) {
                  0 => const _DashboardContent(),
                  1 => const _OrganizerEvents(),
                  2 => const OrganizerAttendeesPage(embedded: true),
                  3 => const OrganizerReportsPage(embedded: true),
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
          onTap: (value) {
            if (value == 4) {
              Navigator.pushNamed(context, AppRoutes.settings);
              return;
            }
            setState(() => index = value);
          },
        ),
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
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(
          message: _message(error),
          onRetry: () => ref.invalidate(organizerOperationalSummaryProvider),
        ),
        data: (summary) => ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 96),
          children: [
            const DesignSectionTitle('إحصائيات التشغيل المحلية'),
            const SizedBox(height: 4),
            const Text(
              'الحضور الفريد = أشخاص مختلفون حضروا فعالية محلية واحدة على الأقل؛ ودخول الجلسات عملية منفصلة لكل جلسة. الأرقام من قاعدة SQLite لهذا الحساب/الجهاز وليست إجمالاً سحابياً.',
              style: TextStyle(color: AppColors.muted),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _MetricCard(
                  value: '${summary.totalUniqueParticipants}',
                  label: 'الحضور الفريد',
                  icon: Icons.groups_rounded,
                ),
                const SizedBox(width: 10),
                _MetricCard(
                  value: '${summary.totalCheckIns}',
                  label: 'دخول الجلسات',
                  icon: Icons.login_outlined,
                ),
                const SizedBox(width: 10),
                _MetricCard(
                  value: '${summary.totalRegistrations}',
                  label: 'التسجيلات',
                  icon: Icons.how_to_reg_outlined,
                  color: AppColors.accent,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                _MetricCard(
                  value: '${summary.ratingCount}',
                  label: 'التقييمات',
                  icon: Icons.star_outline,
                  color: AppColors.accent,
                ),
                const SizedBox(width: 10),
                _MetricCard(
                  value: summary.ratingCount == 0
                      ? '—'
                      : summary.averageRating.toStringAsFixed(1),
                  label: 'متوسط النجوم',
                  icon: Icons.star_rate_outlined,
                ),
                const SizedBox(width: 10),
                _MetricCard(
                  value: '${summary.totalEvents}',
                  label: 'الفعاليات',
                  icon: Icons.event_outlined,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'حالات التذاكر المسجلة محلياً',
                      style: TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 2,
                      children: [
                        Chip(
                          label: Text(
                            'صادرة ${summary.ticketStatusCounts['issued'] ?? 0}',
                          ),
                        ),
                        Chip(
                          label: Text(
                            'مستخدمة ${summary.ticketStatusCounts['used'] ?? 0}',
                          ),
                        ),
                        Chip(
                          label: Text(
                            'منتهية ${summary.ticketStatusCounts['expired'] ?? 0}',
                          ),
                        ),
                        Chip(
                          label: Text(
                            'ملغاة ${summary.ticketStatusCounts['cancelled'] ?? 0}',
                          ),
                        ),
                      ],
                    ),
                    const Text(
                      'حالة «منتهية» تُعرض فقط إذا كانت مخزنة؛ لا يُشتق الانتهاء من الوقت.',
                      style: TextStyle(color: AppColors.muted),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: ListTile(
                leading: const Icon(Icons.fact_check_outlined),
                title: const Text('سجل الحضور'),
                subtitle: const Text('استعراض عمليات الدخول حسب الفعالية.'),
                trailing: const Icon(Icons.chevron_left),
                onTap: () =>
                    Navigator.pushNamed(context, AppRoutes.attendanceLog),
              ),
            ),
            const SizedBox(height: 18),
            _CapacityOverview(summary: summary),
            const SizedBox(height: 18),
            _OperationalChart(events: summary.upcomingEvents),
            const SizedBox(height: 18),
            const DesignSectionTitle('تنبيهات تشغيلية'),
            const SizedBox(height: 10),
            if (summary.lowCapacityEvents.isEmpty)
              const Card(
                child: ListTile(
                  leading: Icon(
                    Icons.check_circle_outline,
                    color: AppColors.success,
                  ),
                  title: Text('لا توجد فعاليات تقترب من السعة القصوى'),
                  subtitle: Text(
                    'تم فحص التسجيلات الحالية من قاعدة SQLite المحلية.',
                  ),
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
            const SizedBox(height: 18),
            const DesignSectionTitle('الفعاليات القادمة'),
            const SizedBox(height: 10),
            if (summary.upcomingEvents.isEmpty)
              const EmptyStateView(
                title: 'لا توجد فعاليات قادمة',
                message: 'أنشئ فعالية جديدة لتظهر في لوحة التشغيل.',
                icon: Icons.event_busy_outlined,
              ),
            ...summary.upcomingEvents
                .take(3)
                .map(
                  (event) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: EventCard(event: event),
                  ),
                ),
          ],
        ),
      );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.value,
    required this.label,
    required this.icon,
    this.color = AppColors.brand,
  });

  final String value;
  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
    child: DesignCard(
      child: Column(
        children: [
          Icon(icon, color: color, size: 27),
          const SizedBox(height: 6),
          Text(
            value,
            style: TextStyle(
              color: color,
              fontSize: 23,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            label,
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ),
    ),
  );
}

class _CapacityOverview extends StatelessWidget {
  const _CapacityOverview({required this.summary});

  final OrganizerOperationalSummary summary;

  @override
  Widget build(BuildContext context) => DesignCard(
    child: Row(
      children: [
        const Icon(Icons.storage_outlined, color: AppColors.accent, size: 34),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'مصدر البيانات',
                style: Theme.of(context).textTheme.titleMedium
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 4),
              Text(
                '${summary.upcomingEvents.length} فعاليات نشطة أو قادمة ضمن نطاق المنظم',
                style: const TextStyle(color: AppColors.muted),
              ),
            ],
          ),
        ),
        const StatusPill(
          label: 'SQLite محلي',
          color: AppColors.success,
          icon: Icons.storage_outlined,
        ),
      ],
    ),
  );
}

class _OperationalChart extends StatelessWidget {
  const _OperationalChart({required this.events});

  final List<dynamic> events;

  @override
  Widget build(BuildContext context) {
    final maxCapacity = events.fold<int>(
      0,
      (max, event) => event.capacity > max ? event.capacity : max,
    );
    return DesignCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'سعة الفعاليات القادمة',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          const Text(
            'مقارنة السعة المسجلة للفعاليات، وليست أعداد حضور متوقعة.',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
          const SizedBox(height: 16),
          if (events.isEmpty)
            const Text(
              'لا توجد بيانات كافية للرسم المحلي.',
              style: TextStyle(color: AppColors.muted),
            )
          else
            SizedBox(
              height: 150,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: events.take(5).map((event) {
                  final ratio = maxCapacity == 0
                      ? 0.0
                      : event.capacity / maxCapacity;
                  return Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 5),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            '${event.capacity}',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppColors.brand,
                            ),
                          ),
                          const SizedBox(height: 5),
                          Flexible(
                            child: FractionallySizedBox(
                              heightFactor: ratio.clamp(.12, 1.0),
                              widthFactor: .55,
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: AppColors.brand,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            event.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }
}

class _OrganizerEvents extends ConsumerWidget {
  const _OrganizerEvents();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(organizerEventsProvider)
      .when(
        loading: () => const LoadingView(),
        error: (error, _) => ErrorView(
          message: _message(error),
          onRetry: () => ref.invalidate(organizerEventsProvider),
        ),
        data: (events) => events.isEmpty
            ? const EmptyStateView(
                title: 'لا توجد فعاليات',
                message: 'أضف فعالية جديدة لتظهر هنا.',
                icon: Icons.event_busy_outlined,
              )
            : ListView(
                padding: const EdgeInsets.fromLTRB(16, 18, 16, 96),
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
      data: (_) => ref.invalidate(organizerEventsProvider),
    );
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
          children: [
            ListTile(
              leading: const Icon(Icons.wifi_off),
              title: const Text('الوضع المحلي'),
              subtitle: const Text('تعمل البيانات من SQLite دون اتصال.'),
              onTap: () =>
                  Navigator.pushNamed(context, AppRoutes.offlineStatus),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.security_outlined),
              title: const Text('الإعدادات والصلاحيات'),
              subtitle: const Text(
                'تُفرض ملكية الفعالية على كل عمليات المنظم.',
              ),
              onTap: () => Navigator.pushNamed(context, AppRoutes.settings),
            ),
          ],
        ),
      ),
    ],
  );
}

String _message(Object error) =>
    error.toString().replaceFirst('Bad state: ', '');
