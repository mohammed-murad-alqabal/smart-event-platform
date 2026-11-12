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
    final catalogBackendEnabled = ref.watch(
      publicCatalogBackendEnabledProvider,
    );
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
            if (index == 0 && !catalogBackendEnabled)
              const _LocalCatalogNotice(),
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
          final now = ref.watch(appNowProvider);
          final upcoming =
              events
                  .where((event) => _isUpcoming(event, now))
                  .where(_matches)
                  .toList()
                ..sort((a, b) => a.startsAt.compareTo(b.startsAt));
          final active = events
              .where((event) => _isActive(event, now))
              .firstOrNull;
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              _ParticipantHero(
                controller: searchController,
                onQueryChanged: (value) => setState(() => query = value),
                onClear: () {
                  searchController.clear();
                  setState(() => query = '');
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 22, 16, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _HomeSectionTitle('فعاليات قادمة'),
                    const SizedBox(height: 12),
                    if (upcoming.isEmpty)
                      EmptyStateView(
                        title: query.trim().isEmpty
                            ? 'لا توجد فعاليات قادمة'
                            : 'لا توجد فعاليات مطابقة',
                        message: query.trim().isEmpty
                            ? 'ستظهر هنا الفعاليات النشطة التي لم يبدأ موعدها بعد.'
                            : 'جرّب تغيير كلمة البحث.',
                        icon: Icons.event_busy_outlined,
                      )
                    else
                      SizedBox(
                        height: 278,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          reverse: true,
                          itemCount: upcoming.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(width: 12),
                          itemBuilder: (context, index) => _HomeEventCard(
                            event: upcoming[index],
                            onTap: () => _openEvent(context, upcoming[index]),
                          ),
                        ),
                      ),
                    if (active != null) ...[
                      const SizedBox(height: 24),
                      const _HomeSectionTitle('فعالية نشطة الآن'),
                      const SizedBox(height: 10),
                      _ActiveEventCard(
                        event: active,
                        onTap: () => _openEvent(context, active),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          );
        },
      );

  void _openEvent(BuildContext context, Event event) {
    Navigator.pushNamed(context, AppRoutes.eventDetails, arguments: event.id);
  }

  bool _matches(Event event) {
    final normalized = query.trim().toLowerCase();
    if (normalized.isEmpty) return true;
    final searchable = [
      event.title,
      event.description,
      event.displayLocation,
      event.organizingEntity,
      event.purpose,
      event.targetAudience,
      ...event.objectives,
      ...event.tracks,
    ].join(' ').toLowerCase();
    return searchable.contains(normalized);
  }

  bool _isUpcoming(Event event, DateTime now) {
    return event.status == 'active' &&
        (!event.isPublicCatalogEvent || event.isPublished) &&
        event.startsAt.isAfter(now);
  }

  bool _isActive(Event event, DateTime now) {
    return event.status == 'active' &&
        (!event.isPublicCatalogEvent || event.isPublished) &&
        event.startsAt.isBefore(now) &&
        event.endsAt.isAfter(now);
  }
}

class _ParticipantHero extends StatelessWidget {
  const _ParticipantHero({
    required this.controller,
    required this.onQueryChanged,
    required this.onClear,
  });

  final TextEditingController controller;
  final ValueChanged<String> onQueryChanged;
  final VoidCallback onClear;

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
              child: Consumer(
                builder: (context, ref, _) => Text(
                  ref
                      .watch(currentUserProvider)
                      .when(
                        loading: () => 'مرحباً',
                        error: (_, __) => 'مرحباً',
                        data: (user) =>
                            user == null ? 'مرحباً' : 'مرحباً، ${user.name}',
                      ),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 26,
                    fontWeight: FontWeight.w800,
                  ),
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
          textDirection: TextDirection.rtl,
          onChanged: onQueryChanged,
          style: const TextStyle(color: AppColors.brand),
          decoration: InputDecoration(
            hintText: 'ابحث عن فعالية...',
            hintStyle: const TextStyle(color: AppColors.muted),
            suffixIcon: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.search, color: AppColors.brand),
                if (controller.text.isNotEmpty)
                  IconButton(
                    onPressed: onClear,
                    icon: const Icon(Icons.clear),
                    tooltip: 'مسح البحث',
                  ),
              ],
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

class _HomeSectionTitle extends StatelessWidget {
  const _HomeSectionTitle(this.title);
  final String title;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Container(
        width: 34,
        height: 3,
        decoration: BoxDecoration(
          color: AppColors.accent,
          borderRadius: BorderRadius.circular(3),
        ),
      ),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          title,
          textAlign: TextAlign.right,
          style: Theme.of(context).textTheme.titleLarge
              ?.copyWith(color: AppColors.brand, fontWeight: FontWeight.w800),
        ),
      ),
    ],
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
            EventCover(event: event, height: 104),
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
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        color: AppColors.brand,
                        fontWeight: FontWeight.w800,
                        fontSize: 16,
                      ),
                    ),
                    const Spacer(),
                    _EventCardMeta(
                      icon: Icons.calendar_month_outlined,
                      text: _shortDate(event.startsAt),
                    ),
                    const SizedBox(height: 5),
                    _EventCardMeta(
                      icon: Icons.location_on_outlined,
                      text: event.displayLocation,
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

class _EventCardMeta extends StatelessWidget {
  const _EventCardMeta({required this.icon, required this.text});
  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: AppColors.accent, size: 17),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          text,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.right,
          style: const TextStyle(color: AppColors.muted, fontSize: 12),
        ),
      ),
    ],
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
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            SizedBox(
              width: 92,
              height: 92,
              child: EventCover(event: event, height: 92, borderRadius: 14),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    event.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      color: AppColors.brand,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    event.displayLocation,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: const TextStyle(color: AppColors.muted),
                  ),
                  const SizedBox(height: 6),
                  const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.podcasts, color: AppColors.accent, size: 18),
                      SizedBox(width: 5),
                      Text(
                        'بدأت الآن',
                        style: TextStyle(
                          color: AppColors.accent,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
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
                    ListTile(
                      leading: const Icon(Icons.bookmarks_outlined),
                      title: const Text('الجلسات المحفوظة'),
                      subtitle: const Text(
                        'عرض جلساتك وفتح تفاصيلها أو إزالة حفظها',
                      ),
                      trailing: const Icon(Icons.chevron_left),
                      onTap: () =>
                          Navigator.pushNamed(context, AppRoutes.savedSessions),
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

class _LocalCatalogNotice extends StatelessWidget {
  const _LocalCatalogNotice();

  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
    color: const Color(0xFFFFF4E8),
    child: const Row(
      children: [
        Icon(Icons.cloud_off_outlined, color: AppColors.accent, size: 16),
        SizedBox(width: 8),
        Expanded(
          child: Text(
            'الكتالوج والحجز السحابي معطّلان حتى تفعيل قواعد Firestore المراجعة.',
            textAlign: TextAlign.right,
            style: TextStyle(fontSize: 12, height: 1.2),
          ),
        ),
      ],
    ),
  );
}

String _shortDate(DateTime value) {
  final local = value.toLocal();
  return '${local.day}/${local.month}/${local.year}';
}

extension<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
