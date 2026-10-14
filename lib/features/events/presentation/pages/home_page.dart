import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../shared/widgets/design_system.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../../recommendations/presentation/pages/recommendations_page.dart';
import '../../domain/entities/event.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  int index = 0;

  @override
  Widget build(BuildContext context) {
    final titles = ['الرئيسية', 'التوصيات', 'جهات الاتصال', 'الملف الشخصي'];
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            if (index != 0)
              AppBar(
                title: Text(titles[index]),
                automaticallyImplyLeading: false,
                actions: [
                  IconButton(
                    onPressed: () => Navigator.pushNamed(
                      context,
                      AppRoutes.notifications,
                    ),
                    icon: const Icon(Icons.notifications_none),
                    tooltip: 'الإشعارات',
                  ),
                ],
              ),
            const OfflineBanner(),
            Expanded(
              child: switch (index) {
                0 => const _HomeContent(),
                1 => const RecommendationsPage(),
                2 => const EmptyStateView(
                    title: 'جهات الاتصال',
                    message: 'لم تتم إضافة جهات اتصال بعد.',
                    icon: Icons.contacts_outlined,
                  ),
                _ => const _ProfileContent(),
              },
            ),
          ],
        ),
      ),
      bottomNavigationBar: DesignBottomNav(
        selectedIndex: index,
        onTap: (value) => setState(() => index = value),
      ),
    );
  }
}

class _HomeContent extends ConsumerStatefulWidget {
  const _HomeContent();

  @override
  ConsumerState<_HomeContent> createState() => _HomeContentState();
}

class _HomeContentState extends ConsumerState<_HomeContent> {
  final searchController = TextEditingController();
  String query = '';

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ref.watch(eventsProvider).when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (_, __) => const EmptyStateView(
          title: 'تعذر تحميل الفعاليات',
          message: 'حدث خطأ أثناء قراءة البيانات المحلية.',
          icon: Icons.error_outline,
        ),
        data: (events) {
          final filtered = events.where(_matches).toList();
          final active = events.where(_isActive).firstOrNull;
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              const _ParticipantHero(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 22, 16, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    DesignSectionTitle(
                      'فعاليات قادمة',
                      action: filtered.isEmpty ? null : 'عرض الكل',
                    ),
                    const SizedBox(height: 12),
                    if (filtered.isEmpty)
                      const EmptyStateView(
                        title: 'لا توجد فعاليات مطابقة',
                        message: 'جرّب تغيير كلمة البحث أو أضف بيانات محلية جديدة.',
                        icon: Icons.event_busy_outlined,
                      )
                    else
                      SizedBox(
                        height: 260,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          reverse: true,
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 12),
                          itemBuilder: (context, index) => _HomeEventCard(
                            event: filtered[index],
                            onTap: () => Navigator.pushNamed(
                              context,
                              AppRoutes.eventDetails,
                              arguments: filtered[index].id,
                            ),
                          ),
                        ),
                      ),
                    if (active != null) ...[
                      const SizedBox(height: 24),
                      const DesignSectionTitle('فعالية نشطة الآن'),
                      const SizedBox(height: 10),
                      _ActiveEventCard(
                        event: active,
                        onTap: () => Navigator.pushNamed(
                          context,
                          AppRoutes.eventDetails,
                          arguments: active.id,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      );

  bool _matches(Event event) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return true;
    return event.title.toLowerCase().contains(normalized) ||
        event.location.toLowerCase().contains(normalized) ||
        event.description.toLowerCase().contains(normalized);
  }

  bool _isActive(Event event) {
    final now = DateTime.now().toUtc();
    return event.status == 'active' &&
        event.startsAt.isBefore(now) &&
        event.endsAt.isAfter(now);
  }
}

class _ParticipantHero extends ConsumerStatefulWidget {
  const _ParticipantHero();

  @override
  ConsumerState<_ParticipantHero> createState() => _ParticipantHeroState();
}

class _ParticipantHeroState extends ConsumerState<_ParticipantHero> {
  final controller = TextEditingController();

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
        decoration: const BoxDecoration(
          color: AppColors.brand,
          borderRadius: BorderRadius.vertical(bottom: Radius.circular(42)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'مرحباً، محمد',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pushNamed(
                    context,
                    AppRoutes.notifications,
                  ),
                  icon: const Icon(
                    Icons.notifications_none,
                    color: Colors.white,
                    size: 30,
                  ),
                  tooltip: 'الإشعارات',
                ),
              ],
            ),
            const SizedBox(height: 10),
            const Align(
              alignment: AlignmentDirectional.centerEnd,
              child: StatusPill(
                label: 'تعمل دون اتصال — التخزين المحلي',
                color: Colors.white,
                icon: Icons.cloud_off_outlined,
              ),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: controller,
              onChanged: (value) {
                final state = context.findAncestorStateOfType<_HomeContentState>();
                state?.setState(() => state.query = value);
              },
              style: const TextStyle(color: AppColors.brand),
              decoration: InputDecoration(
                hintText: 'ابحث عن فعالية...',
                hintStyle: const TextStyle(color: AppColors.muted),
                prefixIcon: const Icon(Icons.search, color: AppColors.brand),
                suffixIcon: controller.text.isEmpty
                    ? null
                    : IconButton(
                        onPressed: () {
                          controller.clear();
                          final state = context.findAncestorStateOfType<_HomeContentState>();
                          state?.setState(() => state.query = '');
                        },
                        icon: const Icon(Icons.clear),
                      ),
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(18),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
      );
}

class _HomeEventCard extends StatelessWidget {
  const _HomeEventCard({required this.event, required this.onTap});
  final Event event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 220,
        child: Card(
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  height: 92,
                  color: AppColors.brand,
                  child: const Icon(
                    Icons.event_available_rounded,
                    color: Colors.white,
                    size: 44,
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          event.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: AppColors.brand,
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        const Spacer(),
                        Text(
                          '${event.startsAt.day}/${event.startsAt.month}/${event.startsAt.year}',
                          style: const TextStyle(color: AppColors.muted),
                        ),
                        Text(
                          event.location,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.muted),
                        ),
                        const SizedBox(height: 8),
                        FilledButton(
                          onPressed: onTap,
                          child: const Text('التسجيل'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _ActiveEventCard extends StatelessWidget {
  const _ActiveEventCard({required this.event, required this.onTap});
  final Event event;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: AppColors.accent),
          borderRadius: BorderRadius.circular(18),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(18),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const Icon(Icons.podcasts, color: AppColors.accent, size: 34),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(event.title, style: const TextStyle(fontWeight: FontWeight.bold)),
                      Text(event.location, style: const TextStyle(color: AppColors.muted)),
                      const Text('بدأت الفعالية الآن', style: TextStyle(color: AppColors.accent)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_left, color: AppColors.brand),
              ],
            ),
          ),
        ),
      );
}

class _ProfileContent extends ConsumerWidget {
  const _ProfileContent();

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const CircleAvatar(
            radius: 42,
            backgroundColor: AppColors.brand,
            child: Icon(Icons.person, color: Colors.white, size: 44),
          ),
          const SizedBox(height: 12),
          Text(
            'محمد مراد',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.bold),
          ),
          const Text('مشارك', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
          const SizedBox(height: 24),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.confirmation_num_outlined),
                  title: const Text('تذاكري'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => Navigator.pushNamed(context, AppRoutes.myTicket),
                ),
                const Divider(height: 1),
                ref.watch(notificationsEnabledProvider).when(
                      loading: () => const ListTile(
                        leading: Icon(Icons.notifications_outlined),
                        title: Text('جاري تحميل إعداد التذكيرات...'),
                      ),
                      error: (_, __) => const ListTile(
                        leading: Icon(Icons.error_outline),
                        title: Text('تعذر تحميل إعداد التذكيرات'),
                      ),
                      data: (enabled) => SwitchListTile(
                        secondary: const Icon(Icons.notifications_outlined),
                        title: const Text('تذكيرات الفعاليات والجلسات'),
                        subtitle: const Text('تنبيه قبل الفعالية والجلسة تلقائياً'),
                        value: enabled,
                        onChanged: (value) => ref.read(notificationsEnabledProvider.notifier).setEnabled(value),
                      ),
                    ),
              ],
            ),
          ),
        ],
      );

}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
