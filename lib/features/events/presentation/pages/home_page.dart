import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_models.dart';
import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../shared/widgets/design_system.dart';
import '../../../../shared/widgets/event_cover.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../recommendations/presentation/pages/recommendations_page.dart';
import '../../../design/presentation/pages/live_design_pages.dart'
    show ContactsPage;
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
            if (index != 0 && index != 2)
              AppBar(
                title: Text(titles[index]),
                automaticallyImplyLeading: false,
                actions: [
                  IconButton(
                    onPressed: () =>
                        Navigator.pushNamed(context, AppRoutes.notifications),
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
                2 => const ContactsPage(),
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
  Widget build(BuildContext context) => ref
      .watch(eventsProvider)
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ErrorView(
          message: 'تعذر تحميل الفعاليات المحلية: $error',
          onRetry: () => ref.invalidate(eventsProvider),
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
                    const DesignSectionTitle('فعاليات قادمة'),
                    const SizedBox(height: 12),
                    if (filtered.isEmpty)
                      const EmptyStateView(
                        title: 'لا توجد فعاليات مطابقة',
                        message:
                            'جرّب تغيير كلمة البحث أو أضف بيانات محلية جديدة.',
                        icon: Icons.event_busy_outlined,
                      )
                    else
                      SizedBox(
                        height: 260,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          reverse: true,
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 12),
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
            Expanded(
              child: Text(
                ref
                    .watch(currentUserProvider)
                    .when(
                      loading: () => 'مرحباً',
                      error: (_, __) => 'مرحباً',
                      data: (user) =>
                          user == null ? 'مرحباً' : 'مرحباً، ${user.name}',
                    ),
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            IconButton(
              onPressed: () =>
                  Navigator.pushNamed(context, AppRoutes.notifications),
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
            label: 'البيانات محفوظة محلياً',
            color: Colors.white,
            icon: Icons.storage_outlined,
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
                      final state = context
                          .findAncestorStateOfType<_HomeContentState>();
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
            EventCover(event: event, height: 92),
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
                      child: const Text('عرض التفاصيل'),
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
                  Text(
                    event.title,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  Text(
                    event.location,
                    style: const TextStyle(color: AppColors.muted),
                  ),
                  const Text(
                    'بدأت الفعالية الآن',
                    style: TextStyle(color: AppColors.accent),
                  ),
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
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(currentUserProvider)
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ErrorView(
          message: 'تعذر تحميل الملف: $error',
          onRetry: () => ref.invalidate(currentUserProvider),
        ),
        data: (user) {
          if (user == null) {
            return const EmptyStateView(
              title: 'لا توجد جلسة محلية',
              message: 'سجّل الدخول لعرض ملفك الشخصي.',
              icon: Icons.person_off_outlined,
            );
          }
          final roleLabel =
              AppRole.values
                  .where((role) => role.storageValue == user.role)
                  .firstOrNull
                  ?.label ??
              'مستخدم';
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              CircleAvatar(
                radius: 44,
                backgroundColor: AppColors.brand,
                child: Text(
                  user.name.isEmpty ? '?' : user.name.characters.first,
                  style: const TextStyle(color: Colors.white, fontSize: 34),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                user.name,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge
                    ?.copyWith(fontWeight: FontWeight.bold),
              ),
              Text(
                roleLabel,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted),
              ),
              const SizedBox(height: 18),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.email_outlined),
                      title: const Text('البريد الإلكتروني'),
                      subtitle: Text(user.email),
                    ),
                    if (user.phone.isNotEmpty) ...[
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.phone_outlined),
                        title: const Text('رقم الهاتف'),
                        subtitle: Text(user.phone),
                      ),
                    ],
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.confirmation_num_outlined),
                      title: const Text('تذاكري'),
                      trailing: const Icon(Icons.chevron_left),
                      onTap: () =>
                          Navigator.pushNamed(context, AppRoutes.myTicket),
                    ),
                    const Divider(height: 1),
                    ref
                        .watch(notificationsEnabledProvider)
                        .when(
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
                            subtitle: const Text(
                              'تنبيه قبل الفعالية والجلسة تلقائياً',
                            ),
                            value: enabled,
                            onChanged: (value) => ref
                                .read(notificationsEnabledProvider.notifier)
                                .setEnabled(value),
                          ),
                        ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () =>
                    Navigator.pushNamed(context, AppRoutes.settings),
                icon: const Icon(Icons.settings_outlined),
                label: const Text('إعدادات الحساب'),
              ),
              const SizedBox(height: 8),
              TextButton.icon(
                onPressed: () async {
                  await ref.read(authControllerProvider.notifier).signOut();
                  if (context.mounted) {
                    Navigator.of(
                      context,
                    ).pushNamedAndRemoveUntil(AppRoutes.splash, (_) => false);
                  }
                },
                icon: const Icon(Icons.logout),
                label: const Text('تسجيل الخروج من هذا الجهاز'),
              ),
            ],
          );
        },
      );
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
