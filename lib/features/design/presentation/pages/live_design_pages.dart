import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_models.dart';
import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/local_data_scope.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../features/auth/data/models/user_model.dart';
import '../../../../features/auth/domain/entities/user.dart';
import '../../../../features/contacts/presentation/pages/business_card_ocr_page.dart';
import '../../../../features/events/domain/entities/event.dart';
import '../../../../features/tickets/presentation/pages/my_tickets_page.dart';
import '../../../../shared/widgets/design_system.dart';
import '../../../../shared/widgets/ui_components.dart';

class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.brand,
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Image.asset('assets/branding/smart_event_logo.png', width: 92, height: 92),
              const SizedBox(height: 24),
              const Text('نظام إدارة الفعاليات الذكي', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              const Text('Smart Event Platform', style: TextStyle(color: Colors.white, fontSize: 17)),
              const SizedBox(height: 60),
              const StatusPill(label: 'يعمل دون إنترنت', color: Colors.white, icon: Icons.cloud_off),
              const SizedBox(height: 30),
              const SizedBox(width: 170, child: LinearProgressIndicator(color: AppColors.accent, backgroundColor: Colors.white24)),
            ],
          ),
        ),
      );
}

class RegistrationPage extends ConsumerStatefulWidget {
  const RegistrationPage({super.key});
  @override
  ConsumerState<RegistrationPage> createState() => _RegistrationPageState();
}

class _RegistrationPageState extends ConsumerState<RegistrationPage> {
  final name = TextEditingController();
  final email = TextEditingController();
  bool saving = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (name.text.trim().isEmpty || email.text.trim().isEmpty) {
      setState(() => error = 'أدخل الاسم والبريد الإلكتروني قبل المتابعة.');
      return;
    }
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final data = await ref.read(localAppDataProvider.future);
      final existing = await data.findUserByEmail(email.text.trim());
      if (existing != null) throw StateError('يوجد حساب محلي بهذا البريد الإلكتروني.');
      final user = User(
        id: 'user-${DateTime.now().microsecondsSinceEpoch}',
        name: name.text.trim(),
        email: email.text.trim(),
        role: AppRole.participant.storageValue,
        createdAt: DateTime.now().toUtc(),
      );
      await data.auth.saveUser(UserModel.fromEntity(user));
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تم إنشاء الحساب المحلي بنجاح.')));
      Navigator.pop(context);
    } catch (e) {
      if (mounted) setState(() => error = e.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: 'إنشاء حساب جديد',
        header: false,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            const Icon(Icons.person_add_alt_1, color: AppColors.brand, size: 58),
            const SizedBox(height: 18),
            const Text('أنشئ حسابك المحلي', textAlign: TextAlign.center, style: TextStyle(fontSize: 24, fontWeight: FontWeight.bold, color: AppColors.brand)),
            const SizedBox(height: 24),
            TextField(controller: name, decoration: const InputDecoration(labelText: 'الاسم الكامل', prefixIcon: Icon(Icons.person_outline))),
            const SizedBox(height: 14),
            TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'البريد الإلكتروني', prefixIcon: Icon(Icons.email_outlined))),
            if (error != null) ...[const SizedBox(height: 12), Text(error!, style: const TextStyle(color: AppColors.danger))],
            const SizedBox(height: 22),
            ElevatedButton.icon(onPressed: saving ? null : _save, icon: saving ? const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white)) : const Icon(Icons.save_outlined), label: Text(saving ? 'جاري الحفظ...' : 'إنشاء الحساب')),
            const SizedBox(height: 12),
            OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('لدي حساب بالفعل')),
          ],
        ),
      );
}

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageScaffold(
        title: 'الملف الشخصي',
        child: ref.watch(currentUserProvider).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => EmptyStateView(title: 'تعذر تحميل الملف', message: e.toString(), icon: Icons.error_outline),
          data: (user) => user == null ? const EmptyStateView(title: 'لا توجد جلسة محلية', message: 'سجّل الدخول لعرض ملفك الشخصي.', icon: Icons.person_off_outlined) : _ProfileBody(user: user),
        ),
      );
}

class _ProfileBody extends StatelessWidget {
  const _ProfileBody({required this.user});
  final User user;

  @override
  Widget build(BuildContext context) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          CircleAvatar(radius: 48, backgroundColor: AppColors.brand, child: Text(user.name.isEmpty ? '?' : user.name.characters.first, style: const TextStyle(color: Colors.white, fontSize: 34, fontWeight: FontWeight.bold))),
          const SizedBox(height: 12),
          Text(user.name, textAlign: TextAlign.center, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: AppColors.brand)),
          Text(AppRole.values.byName(user.role).label, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
          const SizedBox(height: 24),
          DesignCard(child: Column(children: [ListTile(leading: const Icon(Icons.email_outlined), title: const Text('البريد الإلكتروني'), subtitle: Text(user.email)), const Divider(height: 1), ListTile(leading: const Icon(Icons.calendar_today_outlined), title: const Text('تاريخ إنشاء الحساب'), subtitle: Text('${user.createdAt.day}/${user.createdAt.month}/${user.createdAt.year}'))])),
          const SizedBox(height: 16),
          ElevatedButton.icon(onPressed: () => Navigator.pushNamed(context, AppRoutes.settings), icon: const Icon(Icons.settings_outlined), label: const Text('إعدادات الحساب')),
        ],
      );
}

class DigitalBadgePage extends StatelessWidget {
  const DigitalBadgePage({super.key});
  @override
  Widget build(BuildContext context) => const MyTicketsPage();
}

class BusinessCardScannerPage extends StatelessWidget {
  const BusinessCardScannerPage({super.key});
  @override
  Widget build(BuildContext context) => const BusinessCardOcrPage();
}

class ContactsPage extends ConsumerStatefulWidget {
  const ContactsPage({super.key});
  @override
  ConsumerState<ContactsPage> createState() => _ContactsPageState();
}

class _ContactsPageState extends ConsumerState<ContactsPage> {
  String query = '';

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: 'جهات الاتصال',
        child: ref.watch(contactsProvider).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => EmptyStateView(title: 'تعذر تحميل جهات الاتصال', message: e.toString(), icon: Icons.error_outline),
          data: (contacts) {
            final filtered = contacts.where((contact) => query.isEmpty || contact.name.toLowerCase().contains(query.toLowerCase()) || contact.company.toLowerCase().contains(query.toLowerCase())).toList();
            return Column(children: [Padding(padding: const EdgeInsets.all(16), child: TextField(onChanged: (value) => setState(() => query = value), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'ابحث في جهات الاتصال'))), Expanded(child: filtered.isEmpty ? const EmptyStateView(title: 'لا توجد جهات اتصال', message: 'التقط بطاقة عمل عبر OCR لإضافة جهة اتصال محلية.', icon: Icons.contacts_outlined) : ListView.builder(padding: const EdgeInsets.symmetric(horizontal: 16), itemCount: filtered.length, itemBuilder: (context, index) => _ContactCard(contact: filtered[index], onDelete: () async { final user = await ref.read(currentUserProvider.future); if (user == null) return; await LocalDataScope.of(context).contacts.delete(filtered[index].id, user.id); ref.invalidate(contactsProvider); })))]);
          },
        ),
      );
}

class _ContactCard extends StatelessWidget {
  const _ContactCard({required this.contact, required this.onDelete});
  final dynamic contact;
  final VoidCallback onDelete;
  @override
  Widget build(BuildContext context) => Card(child: ListTile(leading: const CircleAvatar(backgroundColor: AppColors.brand, child: Icon(Icons.person, color: Colors.white)), title: Text(contact.name, style: const TextStyle(fontWeight: FontWeight.bold)), subtitle: Text('${contact.company}\n${contact.email}\n${contact.phone}'), isThreeLine: true, trailing: IconButton(onPressed: onDelete, icon: const Icon(Icons.delete_outline), tooltip: 'حذف')));
}

class AttendanceLogPage extends ConsumerWidget {
  const AttendanceLogPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => PageScaffold(title: 'سجل الحضور', organizer: true, child: ref.watch(organizerEventsProvider).when(loading: () => const Center(child: CircularProgressIndicator()), error: (e, _) => EmptyStateView(title: 'تعذر تحميل الفعاليات', message: e.toString(), icon: Icons.error_outline), data: (events) => events.isEmpty ? const EmptyStateView(title: 'لا توجد فعاليات', message: 'أنشئ فعالية لتظهر سجلات الحضور.') : _AttendanceLogBody(event: events.first)));
}

class _AttendanceLogBody extends ConsumerWidget {
  const _AttendanceLogBody({required this.event});
  final Event event;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(organizerAttendanceLogProvider(event.id)).when(loading: () => const Center(child: CircularProgressIndicator()), error: (e, _) => EmptyStateView(title: 'تعذر تحميل السجل', message: e.toString(), icon: Icons.error_outline), data: (records) => ListView(padding: const EdgeInsets.all(16), children: [DesignCard(child: Row(children: [Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${records.length}', style: const TextStyle(fontSize: 32, fontWeight: FontWeight.bold, color: AppColors.brand)), const Text('عمليات حضور محلية')])), const StatusPill(label: 'SQLite', color: AppColors.success, icon: Icons.storage_outlined)])), const SizedBox(height: 14), if (records.isEmpty) const EmptyStateView(title: 'السجل فارغ', message: 'ستظهر عمليات تسجيل الحضور بعد مسح التذاكر.') else ...records.map((record) => Card(child: ListTile(leading: const Icon(Icons.check_circle, color: AppColors.success), title: Text(record.userName), subtitle: Text('${record.sessionTitle}\n${record.email}'), isThreeLine: true, trailing: Text('${record.checkedInAt.hour.toString().padLeft(2, '0')}:${record.checkedInAt.minute.toString().padLeft(2, '0')}'))))]));
}

class RatingsFeedbackPage extends ConsumerWidget {
  const RatingsFeedbackPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => PageScaffold(title: 'التقييمات والملاحظات', organizer: true, child: ref.watch(organizerEventsProvider).when(loading: () => const Center(child: CircularProgressIndicator()), error: (e, _) => EmptyStateView(title: 'تعذر تحميل الفعاليات', message: e.toString(), icon: Icons.error_outline), data: (events) => events.isEmpty ? const EmptyStateView(title: 'لا توجد فعاليات', message: 'أنشئ فعالية لإظهار التقييمات.') : _RatingBody(eventId: events.first.id)));
}

class _RatingBody extends ConsumerWidget {
  const _RatingBody({required this.eventId});
  final String eventId;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(localEventReportProvider(ReportQuery(eventId: eventId))).when(loading: () => const Center(child: CircularProgressIndicator()), error: (e, _) => EmptyStateView(title: 'تعذر تحميل التقييمات', message: e.toString(), icon: Icons.error_outline), data: (report) => ListView(padding: const EdgeInsets.all(16), children: [DesignCard(child: Row(children: [Text(report.averageRating.toStringAsFixed(1), style: const TextStyle(fontSize: 42, fontWeight: FontWeight.bold, color: AppColors.brand)), const SizedBox(width: 16), Text('${report.ratingCount} تقييم محلي\n★★★★★', style: const TextStyle(color: AppColors.accent, fontSize: 18))])), const SizedBox(height: 14), const Text('يُحسب المتوسط من سجلات SQLite ولا تُرسل التقييمات إلى الشبكة.', style: TextStyle(color: AppColors.muted))]));
}

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageScaffold(
        title: 'الإعدادات',
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const DesignSectionTitle('الإعدادات العامة'),
            const SizedBox(height: 8),
            DesignCard(
              child: ref.watch(notificationsEnabledProvider).when(
                    loading: () => const ListTile(
                      title: Text('جاري تحميل إعداد التذكيرات...'),
                    ),
                    error: (e, _) => ListTile(
                      title: const Text('تعذر تحميل الإعداد'),
                      subtitle: Text('$e'),
                    ),
                    data: (enabled) => SwitchListTile(
                      value: enabled,
                      onChanged: (value) => ref
                          .read(notificationsEnabledProvider.notifier)
                          .setEnabled(value),
                      title: const Text('التنبيهات المحلية'),
                      subtitle: const Text('تذكيرات الفعاليات والجلسات'),
                      secondary: const Icon(Icons.notifications_outlined),
                    ),
                  ),
            ),
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => Navigator.pushNamed(
                context,
                AppRoutes.offlineStatus,
              ),
              icon: const Icon(Icons.storage_outlined),
              label: const Text('حالة التخزين والمزامنة المحلية'),
            ),
          ],
        ),
      );
}

class OfflineStatusPage extends ConsumerWidget {
  const OfflineStatusPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageScaffold(
        title: 'حالة الاتصال',
        child: ref.watch(syncSnapshotProvider).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => EmptyStateView(
            title: 'تعذر قراءة حالة التخزين',
            message: e.toString(),
            icon: Icons.error_outline,
          ),
          data: (snapshot) => ListView(
            padding: const EdgeInsets.all(16),
            children: [
              DesignCard(
                child: Column(
                  children: [
                    StatusPill(
                      label: 'Offline-First: ${snapshot.availability.name}',
                      color: AppColors.success,
                      icon: Icons.cloud_off,
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'SQLite هو مصدر الحقيقة الحالي. المزامنة السحابية مؤجلة.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 16),
                    _SyncRow(
                      label: 'عمليات قيد الانتظار',
                      value: '${snapshot.pendingCount}',
                    ),
                    if (snapshot.lastError != null)
                      _SyncRow(label: 'آخر خطأ', value: snapshot.lastError!),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () => ref
                    .read(syncControllerProvider.notifier)
                    .synchronize(),
                icon: const Icon(Icons.sync),
                label: const Text('تشغيل معالجة الطابور المحلي'),
              ),
            ],
          ),
        ),
      );
}

class _SyncRow extends StatelessWidget {
  const _SyncRow({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => ListTile(contentPadding: EdgeInsets.zero, title: Text(label), trailing: Text(value, style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.brand)));
}

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});
  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  String query = '';

  @override
  Widget build(BuildContext context) => PageScaffold(
        title: 'البحث',
        child: ref.watch(eventsProvider).when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => EmptyStateView(
            title: 'تعذر البحث',
            message: e.toString(),
            icon: Icons.error_outline,
          ),
          data: (events) {
            final filtered = events
                .where(
                  (event) =>
                      query.trim().isEmpty ||
                      '${event.title} ${event.location} ${event.description}'
                          .toLowerCase()
                          .contains(query.toLowerCase()),
                )
                .toList();
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextField(
                    onChanged: (value) => setState(() => query = value),
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'ابحث عن فعالية',
                    ),
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? const EmptyStateView(
                          title: 'لا توجد نتائج',
                          message: 'جرّب كلمة بحث مختلفة.',
                          icon: Icons.search_off,
                        )
                      : ListView(
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          children: filtered
                              .map(
                                (event) => EventCard(
                                  event: event,
                                  onTap: () => Navigator.pushNamed(
                                    context,
                                    AppRoutes.eventDetails,
                                    arguments: event.id,
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                ),
              ],
            );
          },
        ),
      );
}

class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => PageScaffold(title: 'الإشعارات', child: ref.watch(currentTicketsProvider).when(loading: () => const Center(child: CircularProgressIndicator()), error: (e, _) => EmptyStateView(title: 'تعذر تحميل الإشعارات المحلية', message: e.toString(), icon: Icons.error_outline), data: (tickets) => tickets.isEmpty ? const EmptyStateView(title: 'لا توجد إشعارات', message: 'ستظهر هنا تذكيرات التذاكر والفعاليات المسجلة.', icon: Icons.notifications_none) : ListView(padding: const EdgeInsets.all(16), children: tickets.map((ticket) => _TicketNotification(ticket: ticket)).toList())));
}

class _TicketNotification extends ConsumerWidget {
  const _TicketNotification({required this.ticket});
  final dynamic ticket;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref.watch(ticketEventProvider(ticket)).when(loading: () => const Card(child: ListTile(title: Text('جاري تحميل إشعار الفعالية...'))), error: (_, __) => const SizedBox.shrink(), data: (event) => event == null ? const SizedBox.shrink() : Card(child: ListTile(leading: const CircleAvatar(backgroundColor: AppColors.accent, child: Icon(Icons.notifications, color: Colors.white)), title: Text('تذكير: ${event.title}'), subtitle: Text('حالة التذكرة المحلية: ${ticket.status}'), trailing: const Icon(Icons.chevron_left))));
}
