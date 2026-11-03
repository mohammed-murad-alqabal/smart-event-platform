import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_models.dart';
import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/local_data_scope.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../features/auth/domain/entities/user.dart';
import '../../../../core/utils/input_validators.dart';
import '../../../../core/sync/sync_manager.dart';
import '../../../../features/contacts/presentation/pages/business_card_ocr_page.dart';
import '../../../../features/contacts/data/models/business_contact_model.dart';
import '../../../../features/events/domain/entities/event.dart';
import '../../../../features/tickets/data/models/ticket_model.dart';
import '../../../../features/tickets/presentation/pages/my_tickets_page.dart';
import '../../../../shared/widgets/design_system.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../../../shared/widgets/state_views.dart';

class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.brand,
    body: Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Image.asset(
            'assets/branding/smart_event_logo.png',
            width: 92,
            height: 92,
          ),
          const SizedBox(height: 24),
          const Text(
            'منصة إدارة الفعاليات',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 28,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Smart Event Platform',
            style: TextStyle(color: Colors.white, fontSize: 17),
          ),
          const SizedBox(height: 60),
          const StatusPill(
            label: 'البيانات محفوظة محلياً',
            color: Colors.white,
            icon: Icons.storage_outlined,
          ),
          const SizedBox(height: 30),
          const SizedBox(
            width: 170,
            child: LinearProgressIndicator(
              color: AppColors.accent,
              backgroundColor: Colors.white24,
            ),
          ),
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
  final _formKey = GlobalKey<FormState>();
  final name = TextEditingController();
  final email = TextEditingController();
  final phone = TextEditingController();
  final password = TextEditingController();
  final confirmPassword = TextEditingController();
  AppRole role = AppRole.participant;
  bool saving = false;
  bool showPassword = false;
  bool showConfirmation = false;
  String? error;

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    phone.dispose();
    password.dispose();
    confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      saving = true;
      error = null;
    });
    try {
      final user = await ref
          .read(authControllerProvider.notifier)
          .register(
            name: name.text,
            email: email.text,
            phone: phone.text,
            password: password.text,
            role: role,
          );
      if (!mounted) return;
      final destination = switch (user.role) {
        'organizer' => AppRoutes.organizer,
        'admin' => AppRoutes.admin,
        _ => AppRoutes.home,
      };
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pushNamedAndRemoveUntil(destination, (_) => false);
      if (role == AppRole.organizer) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text(
              'تم إنشاء حساب مشارك، وحُفظ طلب صلاحية المنظم للمراجعة.',
            ),
          ),
        );
      }
    } catch (e) {
      if (mounted)
        setState(() => error = e.toString().replaceFirst('Bad state: ', ''));
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'إنشاء حساب جديد',
    header: false,
    child: Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Icon(Icons.person_add_alt_1, color: AppColors.brand, size: 58),
          const SizedBox(height: 18),
          const Text(
            'أنشئ حسابك عبر Firebase',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.bold,
              color: AppColors.brand,
            ),
          ),
          const SizedBox(height: 24),
          TextFormField(
            controller: name,
            textCapitalization: TextCapitalization.words,
            decoration: const InputDecoration(
              labelText: 'الاسم الكامل',
              prefixIcon: Icon(Icons.person_outline),
            ),
            validator: (value) => value == null || value.trim().isEmpty
                ? 'أدخل الاسم الكامل.'
                : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(
              labelText: 'البريد الإلكتروني',
              prefixIcon: Icon(Icons.email_outlined),
            ),
            validator: InputValidators.email,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: phone,
            keyboardType: TextInputType.phone,
            decoration: const InputDecoration(
              labelText: 'رقم الهاتف (اختياري)',
              prefixIcon: Icon(Icons.phone_outlined),
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: password,
            obscureText: !showPassword,
            decoration: InputDecoration(
              labelText: 'كلمة المرور',
              prefixIcon: const Icon(Icons.lock_outline),
              helperText: 'ثمانية أحرف على الأقل.',
              suffixIcon: IconButton(
                tooltip: showPassword
                    ? 'إخفاء كلمة المرور'
                    : 'إظهار كلمة المرور',
                onPressed: () => setState(() => showPassword = !showPassword),
                icon: Icon(
                  showPassword ? Icons.visibility_off : Icons.visibility,
                ),
              ),
            ),
            validator: InputValidators.password,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: confirmPassword,
            obscureText: !showConfirmation,
            decoration: InputDecoration(
              labelText: 'تأكيد كلمة المرور',
              prefixIcon: const Icon(Icons.lock_reset_outlined),
              suffixIcon: IconButton(
                tooltip: showConfirmation ? 'إخفاء التأكيد' : 'إظهار التأكيد',
                onPressed: () =>
                    setState(() => showConfirmation = !showConfirmation),
                icon: Icon(
                  showConfirmation ? Icons.visibility_off : Icons.visibility,
                ),
              ),
            ),
            validator: (value) =>
                value != password.text ? 'كلمتا المرور غير متطابقتين.' : null,
          ),
          const SizedBox(height: 18),
          Text('نوع الحساب', style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 8),
          SegmentedButton<AppRole>(
            segments: const [
              ButtonSegment(value: AppRole.participant, label: Text('مشارك')),
              ButtonSegment(value: AppRole.organizer, label: Text('منظم')),
            ],
            selected: {role},
            onSelectionChanged: saving
                ? null
                : (value) => setState(() => role = value.first),
          ),
          const SizedBox(height: 8),
          Text(
            role == AppRole.organizer
                ? 'سيُنشأ الحساب كمشارك، ويُحفظ طلب صلاحية المنظم للمراجعة.'
                : 'يُنشأ الحساب بدور مشارك، ويمكن طلب صلاحية المنظم لاحقاً.',
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.muted, fontSize: 12),
          ),
          if (error != null) ...[
            const SizedBox(height: 12),
            Semantics(
              liveRegion: true,
              child: Text(
                error!,
                style: const TextStyle(color: AppColors.danger),
              ),
            ),
          ],
          const SizedBox(height: 22),
          ElevatedButton.icon(
            onPressed: saving ? null : _save,
            icon: saving
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.person_add_alt_1),
            label: Text(saving ? 'جارٍ إنشاء الحساب...' : 'إنشاء الحساب'),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: saving ? null : () => Navigator.pop(context),
            child: const Text('لدي حساب بالفعل'),
          ),
        ],
      ),
    ),
  );
}

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageScaffold(
    title: 'الملف الشخصي',
    child: ref
        .watch(currentUserProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => EmptyStateView(
            title: 'تعذر تحميل الملف',
            message: e.toString(),
            icon: Icons.error_outline,
          ),
          data: (user) => user == null
              ? const EmptyStateView(
                  title: 'لا توجد جلسة نشطة',
                  message: 'سجّل الدخول لعرض ملفك الشخصي.',
                  icon: Icons.person_off_outlined,
                )
              : _ProfileBody(user: user),
        ),
  );
}

class _ProfileBody extends ConsumerWidget {
  const _ProfileBody({required this.user});
  final User user;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      CircleAvatar(
        radius: 48,
        backgroundColor: AppColors.brand,
        child: Text(
          user.name.isEmpty ? '?' : user.name.characters.first,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 34,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      const SizedBox(height: 12),
      Text(
        user.name,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.bold,
          color: AppColors.brand,
        ),
      ),
      Text(
        AppRole.values.byName(user.role).label,
        textAlign: TextAlign.center,
        style: const TextStyle(color: AppColors.muted),
      ),
      const SizedBox(height: 24),
      DesignCard(
        child: Column(
          children: [
            ListTile(
              leading: const Icon(Icons.email_outlined),
              title: const Text('البريد الإلكتروني'),
              subtitle: Text(user.email),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.phone_outlined),
              title: const Text('رقم الهاتف'),
              subtitle: Text(
                user.phone.isEmpty ? 'لم يضف رقم هاتف' : user.phone,
              ),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.calendar_today_outlined),
              title: const Text('تاريخ إنشاء الحساب'),
              subtitle: Text(
                '${user.createdAt.day}/${user.createdAt.month}/${user.createdAt.year}',
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 16),
      ElevatedButton.icon(
        onPressed: () => Navigator.pushNamed(context, AppRoutes.settings),
        icon: const Icon(Icons.settings_outlined),
        label: const Text('إعدادات الحساب'),
      ),
      const SizedBox(height: 10),
      OutlinedButton.icon(
        onPressed: () async {
          await ref.read(authControllerProvider.notifier).signOut();
          if (context.mounted) {
            Navigator.of(context)
                .pushNamedAndRemoveUntil(AppRoutes.splash, (_) => false);
          }
        },
        icon: const Icon(Icons.logout),
        label: const Text('تسجيل الخروج من هذا الجهاز'),
      ),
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
    child: ref
        .watch(contactsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => ErrorView(
            message: 'تعذر تحميل جهات الاتصال المحلية: $error',
            onRetry: () => ref.invalidate(contactsProvider),
          ),
          data: (contacts) {
            final normalizedQuery = query.trim().toLowerCase();
            final filtered = contacts.where((contact) {
              if (normalizedQuery.isEmpty) return true;
              return '${contact.name} ${contact.company} ${contact.email} ${contact.phone}'
                  .toLowerCase()
                  .contains(normalizedQuery);
            }).toList();
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: TextField(
                    onChanged: (value) => setState(() => query = value),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: 'ابحث في الاسم أو الجهة أو البريد أو الهاتف',
                      suffixIcon: query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'مسح البحث',
                              onPressed: () => setState(() => query = ''),
                              icon: const Icon(Icons.clear),
                            ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () async {
                        await Navigator.pushNamed(
                          context,
                          AppRoutes.ocrScanner,
                        );
                        if (mounted) ref.invalidate(contactsProvider);
                      },
                      icon: const Icon(Icons.document_scanner_outlined),
                      label: const Text('إضافة من بطاقة عمل'),
                    ),
                  ),
                ),
                Expanded(
                  child: filtered.isEmpty
                      ? EmptyStateView(
                          title: query.isEmpty
                              ? 'لا توجد جهات اتصال'
                              : 'لا توجد نتائج',
                          message: query.isEmpty
                              ? 'التقط بطاقة عمل عبر OCR لإضافتها محلياً بعد مراجعتها.'
                              : 'جرّب كلمة بحث مختلفة أو امسح البحث.',
                          icon: Icons.contacts_outlined,
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                          itemCount: filtered.length,
                          itemBuilder: (context, index) {
                            final contact = filtered[index];
                            return _ContactCard(
                              contact: contact,
                              onDelete: () => _deleteContact(context, contact),
                            );
                          },
                        ),
                ),
              ],
            );
          },
        ),
  );

  Future<void> _deleteContact(
    BuildContext context,
    BusinessContactModel contact,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف جهة الاتصال؟'),
        content: Text('سيتم حذف بيانات ${contact.name} من هذا الجهاز.'),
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
    if (confirmed != true || !mounted) return;
    try {
      final user = await ref.read(currentUserProvider.future);
      if (user == null) throw StateError('انتهت الجلسة؛ سجّل الدخول مجدداً.');
      await LocalDataScope.of(context).contacts.delete(contact.id, user.id);
      ref.invalidate(contactsProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حذف جهة الاتصال محلياً.')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('تعذر حذف جهة الاتصال: $error')));
      }
    }
  }
}

class _ContactCard extends StatelessWidget {
  const _ContactCard({required this.contact, required this.onDelete});
  final BusinessContactModel contact;
  final VoidCallback onDelete;
  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      leading: const CircleAvatar(
        backgroundColor: AppColors.brand,
        child: Icon(Icons.person, color: Colors.white),
      ),
      title: Text(
        contact.name,
        style: const TextStyle(fontWeight: FontWeight.bold),
      ),
      subtitle: Text('${contact.company}\n${contact.email}\n${contact.phone}'),
      isThreeLine: true,
      trailing: IconButton(
        onPressed: onDelete,
        icon: const Icon(Icons.delete_outline),
        tooltip: 'حذف',
      ),
    ),
  );
}

class AttendanceLogPage extends ConsumerStatefulWidget {
  const AttendanceLogPage({super.key});

  @override
  ConsumerState<AttendanceLogPage> createState() => _AttendanceLogPageState();
}

class _AttendanceLogPageState extends ConsumerState<AttendanceLogPage> {
  String? selectedEventId;

  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'سجل الحضور',
    organizer: true,
    child: ref
        .watch(organizerEventsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => ErrorView(
            message: 'تعذر تحميل فعالياتك المحلية: $error',
            onRetry: () => ref.invalidate(organizerEventsProvider),
          ),
          data: (events) {
            if (events.isEmpty) {
              return const EmptyStateView(
                title: 'لا توجد فعاليات',
                message: 'أنشئ فعالية لتظهر سجلات الحضور.',
              );
            }
            final selected =
                events
                    .where((event) => event.id == selectedEventId)
                    .firstOrNull ??
                events.first;
            return Column(
              children: [
                _OrganizerEventPicker(
                  events: events,
                  selectedEventId: selected.id,
                  onChanged: (value) => setState(() => selectedEventId = value),
                ),
                Expanded(child: _AttendanceLogBody(event: selected)),
              ],
            );
          },
        ),
  );
}

class _AttendanceLogBody extends ConsumerWidget {
  const _AttendanceLogBody({required this.event});
  final Event event;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(organizerAttendanceLogProvider(event.id))
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyStateView(
          title: 'تعذر تحميل السجل',
          message: e.toString(),
          icon: Icons.error_outline,
        ),
        data: (records) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DesignCard(
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${records.length}',
                          style: const TextStyle(
                            fontSize: 32,
                            fontWeight: FontWeight.bold,
                            color: AppColors.brand,
                          ),
                        ),
                        const Text('عمليات حضور محلية'),
                      ],
                    ),
                  ),
                  const StatusPill(
                    label: 'SQLite',
                    color: AppColors.success,
                    icon: Icons.storage_outlined,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (records.isEmpty)
              const EmptyStateView(
                title: 'السجل فارغ',
                message: 'ستظهر عمليات تسجيل الحضور بعد مسح التذاكر.',
              )
            else
              ...records.map(
                (record) => Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.check_circle,
                      color: AppColors.success,
                    ),
                    title: Text(record.userName),
                    subtitle: Text('${record.sessionTitle}\n${record.email}'),
                    isThreeLine: true,
                    trailing: Text(
                      '${record.checkedInAt.hour.toString().padLeft(2, '0')}:${record.checkedInAt.minute.toString().padLeft(2, '0')}',
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
}

class RatingsFeedbackPage extends ConsumerStatefulWidget {
  const RatingsFeedbackPage({super.key});

  @override
  ConsumerState<RatingsFeedbackPage> createState() =>
      _RatingsFeedbackPageState();
}

class _RatingsFeedbackPageState extends ConsumerState<RatingsFeedbackPage> {
  String? selectedEventId;

  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'التقييمات والملاحظات',
    organizer: true,
    child: ref
        .watch(organizerEventsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => ErrorView(
            message: 'تعذر تحميل فعالياتك المحلية: $error',
            onRetry: () => ref.invalidate(organizerEventsProvider),
          ),
          data: (events) {
            if (events.isEmpty) {
              return const EmptyStateView(
                title: 'لا توجد فعاليات',
                message: 'أنشئ فعالية لإظهار التقييمات.',
              );
            }
            final selected =
                events
                    .where((event) => event.id == selectedEventId)
                    .firstOrNull ??
                events.first;
            return Column(
              children: [
                _OrganizerEventPicker(
                  events: events,
                  selectedEventId: selected.id,
                  onChanged: (value) => setState(() => selectedEventId = value),
                ),
                Expanded(child: _RatingBody(eventId: selected.id)),
              ],
            );
          },
        ),
  );
}

class _OrganizerEventPicker extends StatelessWidget {
  const _OrganizerEventPicker({
    required this.events,
    required this.selectedEventId,
    required this.onChanged,
  });

  final List<Event> events;
  final String selectedEventId;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
    child: DropdownButtonFormField<String>(
      initialValue: selectedEventId,
      isExpanded: true,
      decoration: const InputDecoration(labelText: 'الفعالية'),
      items: events
          .map(
            (event) => DropdownMenuItem(
              value: event.id,
              child: Text(
                event.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          )
          .toList(),
      onChanged: onChanged,
    ),
  );
}

class _RatingBody extends ConsumerWidget {
  const _RatingBody({required this.eventId});
  final String eventId;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(localEventReportProvider(ReportQuery(eventId: eventId)))
      .when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyStateView(
          title: 'تعذر تحميل التقييمات',
          message: e.toString(),
          icon: Icons.error_outline,
        ),
        data: (report) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DesignCard(
              child: Row(
                children: [
                  Text(
                    report.averageRating.toStringAsFixed(1),
                    style: const TextStyle(
                      fontSize: 42,
                      fontWeight: FontWeight.bold,
                      color: AppColors.brand,
                    ),
                  ),
                  const SizedBox(width: 16),
                  Text(
                    '${report.ratingCount} تقييم محلي\n★★★★★',
                    style: const TextStyle(
                      color: AppColors.accent,
                      fontSize: 18,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'يُحسب المتوسط من سجلات SQLite ولا تُرسل التقييمات إلى الشبكة.',
              style: TextStyle(color: AppColors.muted),
            ),
          ],
        ),
      );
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
          child: ref
              .watch(notificationsEnabledProvider)
              .when(
                loading: () => const ListTile(
                  title: Text('جاري تحميل إعداد التذكيرات...'),
                ),
                error: (_, _) => const ListTile(
                  title: const Text('تعذر تحميل الإعداد'),
                  subtitle: Text(
                    'تحقق من التخزين المحلي ثم أعد فتح الإعدادات.',
                  ),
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
        const SizedBox(height: 12),
        DesignCard(
          child: ref
              .watch(pushNotificationsEnabledProvider)
              .when(
                loading: () => const ListTile(
                  title: Text('جاري تحميل إعداد الإشعارات الفورية...'),
                ),
                error: (_, _) => const ListTile(
                  title: Text('تعذر تحميل إعداد الإشعارات الفورية'),
                ),
                data: (enabled) => SwitchListTile(
                  value: enabled,
                  onChanged: (value) =>
                      _setPushNotificationsEnabled(context, ref, value),
                  title: const Text('الإشعارات الفورية'),
                  subtitle: const Text('استقبال رسائل Firebase على هذا الجهاز'),
                  secondary: const Icon(Icons.notifications_active_outlined),
                ),
              ),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: () =>
              Navigator.pushNamed(context, AppRoutes.offlineStatus),
          icon: const Icon(Icons.storage_outlined),
          label: const Text('حالة التخزين والمزامنة المحلية'),
        ),
        const SizedBox(height: 14),
        FilledButton.tonalIcon(
          onPressed: () => _signOut(context, ref),
          icon: const Icon(Icons.logout),
          label: const Text('تسجيل الخروج من هذا الجهاز'),
        ),
      ],
    ),
  );

  Future<void> _setPushNotificationsEnabled(
    BuildContext context,
    WidgetRef ref,
    bool enabled,
  ) async {
    try {
      final granted = await ref
          .read(pushNotificationsEnabledProvider.notifier)
          .setEnabled(enabled);
      if (enabled && !granted && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('لم يُمنح إذن الإشعارات؛ فعّله من إعدادات الجهاز.'),
          ),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تحديث إعداد الإشعارات: $error')),
        );
      }
    }
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تسجيل الخروج؟'),
        content: const Text(
          'ستبقى البيانات المحلية على هذا الجهاز، وسيتم إنهاء الجلسة الحالية.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تسجيل الخروج'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(authControllerProvider.notifier).signOut();
    if (context.mounted) {
      Navigator.of(context)
          .pushNamedAndRemoveUntil(AppRoutes.splash, (_) => false);
    }
  }
}

class OfflineStatusPage extends ConsumerWidget {
  const OfflineStatusPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final action = ref.watch(syncControllerProvider);
    return PageScaffold(
      title: 'حالة البيانات المحلية',
      child: ref
          .watch(syncSnapshotProvider)
          .when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (_, _) => ErrorView(
              message: 'تعذر قراءة حالة البيانات على هذا الجهاز.',
              onRetry: () => ref.invalidate(syncSnapshotProvider),
            ),
            data: (snapshot) => ListView(
              padding: const EdgeInsets.all(16),
              children: [
                DesignCard(
                  child: Column(
                    children: [
                      StatusPill(
                        label: switch (snapshot.availability) {
                          SyncAvailability.localOnly =>
                            'التخزين محلي — السحابة مؤجلة',
                          SyncAvailability.ready =>
                            'جاهز لمعالجة البيانات المحلية',
                          SyncAvailability.syncing =>
                            'جارٍ معالجة الطابور المحلي',
                          SyncAvailability.failed =>
                            'تعذرت معالجة بعض العمليات',
                        },
                        color: snapshot.availability == SyncAvailability.failed
                            ? AppColors.danger
                            : AppColors.success,
                        icon: snapshot.availability == SyncAvailability.failed
                            ? Icons.error_outline
                            : Icons.storage_outlined,
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'تعمل التسجيلات والتذاكر وبياناتك من SQLite على هذا الجهاز. لا توجد مزامنة سحابية مفعلة في هذا الإصدار.',
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      _SyncRow(
                        label: 'عمليات محلية قيد المعالجة',
                        value: '${snapshot.pendingCount}',
                      ),
                      if (snapshot.lastError != null)
                        _SyncRow(label: 'آخر خطأ', value: snapshot.lastError!),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: action.isLoading
                      ? null
                      : () => _processQueue(context, ref),
                  icon: action.isLoading
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.sync),
                  label: Text(
                    action.isLoading
                        ? 'جارٍ فحص الطابور...'
                        : 'فحص الطابور المحلي',
                  ),
                ),
              ],
            ),
          ),
    );
  }

  Future<void> _processQueue(BuildContext context, WidgetRef ref) async {
    await ref.read(syncControllerProvider.notifier).synchronize();
    if (!context.mounted) return;
    final result = ref.read(syncControllerProvider);
    final failed =
        result.hasError ||
        result.valueOrNull?.availability == SyncAvailability.failed;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          failed
              ? 'تعذرت معالجة بعض العمليات المحلية. راجع تفاصيل الحالة.'
              : 'تم فحص الطابور المحلي؛ لا توجد مزامنة سحابية مفعلة.',
        ),
      ),
    );
  }
}

class _SyncRow extends StatelessWidget {
  const _SyncRow({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => ListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(label),
    trailing: Text(
      value,
      style: const TextStyle(
        fontWeight: FontWeight.bold,
        color: AppColors.brand,
      ),
    ),
  );
}

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});
  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final searchController = TextEditingController();
  String query = '';

  @override
  void dispose() {
    searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PageScaffold(
    title: 'البحث',
    child: ref
        .watch(eventsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => ErrorView(
            message: 'تعذر البحث في الفعاليات المحلية: $error',
            onRetry: () => ref.invalidate(eventsProvider),
          ),
          data: (events) {
            final normalizedQuery = query.trim().toLowerCase();
            final filtered = events
                .where(
                  (event) =>
                      normalizedQuery.isEmpty ||
                      '${event.title} ${event.location} ${event.description}'
                          .toLowerCase()
                          .contains(normalizedQuery),
                )
                .toList();
            return Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: TextField(
                    controller: searchController,
                    onChanged: (value) => setState(() => query = value),
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: 'ابحث عن فعالية محلية',
                      suffixIcon: query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'مسح البحث',
                              onPressed: () {
                                searchController.clear();
                                setState(() => query = '');
                              },
                              icon: const Icon(Icons.clear),
                            ),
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
  Widget build(BuildContext context, WidgetRef ref) => PageScaffold(
    title: 'الإشعارات',
    child: ref
        .watch(currentTicketsProvider)
        .when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (error, _) => ErrorView(
            message: 'تعذر تحميل تذكيرات التذاكر المحلية: $error',
            onRetry: () => ref.invalidate(currentTicketsProvider),
          ),
          data: (tickets) {
            final activeTickets = tickets
                .where((ticket) => ticket.status == 'issued')
                .toList();
            return activeTickets.isEmpty
                ? const EmptyStateView(
                    title: 'لا توجد تذاكر نشطة',
                    message: 'تُشتق هذه التذكيرات من تذاكر الدخول الصادرة على هذا الجهاز.',
                    icon: Icons.notifications_none,
                  )
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const Text(
                        'تذكيرات مشتقة من تذاكرك المحلية؛ لا توجد خدمة إشعارات سحابية.',
                        style: TextStyle(color: AppColors.muted),
                      ),
                      const SizedBox(height: 10),
                      ...activeTickets.map(
                        (ticket) => _TicketNotification(ticket: ticket),
                      ),
                    ],
                  );
          },
        ),
  );
}

class _TicketNotification extends ConsumerWidget {
  const _TicketNotification({required this.ticket});
  final TicketModel ticket;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(ticketEventProvider(ticket))
      .when(
        loading: () => const Card(
          child: ListTile(title: Text('جاري تحميل إشعار الفعالية...')),
        ),
        error: (_, __) => const SizedBox.shrink(),
        data: (event) =>
            event == null || !event.startsAt.isAfter(DateTime.now().toUtc())
            ? const SizedBox.shrink()
            : Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.accent,
                    child: Icon(Icons.notifications, color: Colors.white),
                  ),
                  title: Text('تذكير: ${event.title}'),
                  subtitle: Text(
                    'تذكرة ${_ticketStatusLabel(ticket.status)} • ${event.startsAt.day}/${event.startsAt.month}/${event.startsAt.year}',
                  ),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => Navigator.pushNamed(
                    context,
                    AppRoutes.eventDetails,
                    arguments: event.id,
                  ),
                ),
              ),
      );
}

String _ticketStatusLabel(String status) => switch (status) {
  'issued' => 'صادرة',
  'cancelled' => 'ملغاة',
  'used' => 'مستخدمة',
  'expired' => 'منتهية',
  _ => status,
};
