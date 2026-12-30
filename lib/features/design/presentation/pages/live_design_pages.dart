import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart' as firebase_auth;
import 'package:firebase_core/firebase_core.dart';

import '../../../../app/app_models.dart';
import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/local_data_scope.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../features/auth/domain/entities/user.dart';
import '../../../../core/cloud/cloud_feature_flags.dart';
import '../../../../core/cloud/cloud_sync_service.dart';
import '../../../../core/settings/app_preferences.dart';
import '../../../../core/utils/input_validators.dart';
import '../../../../features/contacts/presentation/pages/business_card_ocr_page.dart';
import '../../../../features/contacts/data/models/business_contact_model.dart';
import '../../../../features/events/domain/entities/event.dart';
import '../../../../features/tickets/data/models/ticket_model.dart';
import '../../../../features/tickets/presentation/pages/my_tickets_page.dart';
import 'splash_page.dart';
import '../../../../shared/widgets/design_system.dart';
import '../../../../shared/widgets/ui_components.dart';
import '../../../../shared/widgets/state_views.dart';

class SplashPage extends StatelessWidget {
  const SplashPage({
    this.onAnimationComplete,
    this.motionDuration = splashMinDuration,
    super.key,
  });

  final VoidCallback? onAnimationComplete;
  final Duration motionDuration;

  @override
  Widget build(BuildContext context) => AnimatedSplashPage(
    onAnimationComplete: onAnimationComplete,
    motionDuration: motionDuration,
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
            role: AppRole.participant,
          );
      if (!mounted) return;
      final destination = switch (user.role) {
        'organizer' => AppRoutes.organizer,
        'admin' => AppRoutes.admin,
        _ => AppRoutes.home,
      };
      final messenger = ScaffoldMessenger.of(context);
      Navigator.of(context).pushNamedAndRemoveUntil(destination, (_) => false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            CloudFeatureFlags.syncEnabled
                ? 'حُفظ حسابك كمشارك؛ ستُستخدم السحابة عند توفر الاتصال وحساب مصادق عليه.'
                : 'حُفظ حسابك كمشارك محلياً على هذا الجهاز.',
          ),
        ),
      );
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
    header: true,
    child: Form(
      key: _formKey,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            CloudFeatureFlags.syncEnabled
                ? 'أنشئ حساباً سحابياً أو امسك نسخة محلية للاتصال عند الانقطاع'
                : 'أنشئ حساباً محلياً على هذا الجهاز',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted),
          ),
          const SizedBox(height: 16),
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
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Text(
                CloudFeatureFlags.syncEnabled
                    ? 'يُنشأ الحساب كمشارك في Firebase ولا يمنح نفسه دور المنظم أو المدير. تُدار الأدوار من حساب مدير موثق.'
                    : 'يُنشأ الحساب الجديد كمشارك. يعيّن مدير الجهاز دور المنظم أو المدير للحسابات من لوحة إدارة المستخدمين.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, height: 1.4),
              ),
            ),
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
          error: (e, _) => ErrorView(
            message: 'تحقق من الجلسة والاتصال ثم أعد المحاولة.',
            onRetry: () => ref.invalidate(currentUserProvider),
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
  Widget build(BuildContext context, WidgetRef ref) {
    final signingOut = ref.watch(authControllerProvider).isLoading;
    return ListView(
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
          onPressed: signingOut ? null : () => _signOut(context, ref),
          icon: signingOut
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.logout),
          label: Text(
            signingOut ? 'جارٍ إنهاء الجلسة...' : 'تسجيل الخروج من هذا الجهاز',
          ),
        ),
      ],
    );
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(authControllerProvider.notifier).signOut();
      if (context.mounted) {
        Navigator.of(context)
            .pushNamedAndRemoveUntil(AppRoutes.splash, (_) => false);
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر إنهاء الجلسة. أعد المحاولة.')),
        );
      }
    }
  }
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
  String? deletingContactId;
  String? editingContactId;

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
            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: Padding(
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
                ),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => Navigator.pushNamed(
                              context,
                              AppRoutes.myContactCard,
                            ),
                            icon: const Icon(Icons.qr_code_2),
                            label: const Text('بطاقتي الرقمية'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.icon(
                            onPressed: () async {
                              await Navigator.pushNamed(
                                context,
                                AppRoutes.scanContactCard,
                              );
                              if (mounted) ref.invalidate(contactsProvider);
                            },
                            icon: const Icon(Icons.qr_code_scanner),
                            label: const Text('مسح بطاقة'),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: Padding(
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
                ),
                if (filtered.isEmpty)
                  SliverToBoxAdapter(
                    child: EmptyStateView(
                      title: query.isEmpty
                          ? 'لا توجد جهات اتصال'
                          : 'لا توجد نتائج',
                      message: query.isEmpty
                          ? 'التقط بطاقة عمل عبر OCR لإضافتها محلياً بعد مراجعتها.'
                          : 'جرّب كلمة بحث مختلفة أو امسح البحث.',
                      icon: Icons.contacts_outlined,
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    sliver: SliverList(
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final contact = filtered[index];
                        return _ContactCard(
                          contact: contact,
                          editing: editingContactId == contact.id,
                          onEdit: editingContactId == contact.id
                              ? null
                              : () => _editContact(context, contact),
                          onDelete: deletingContactId == contact.id
                              ? null
                              : () => _deleteContact(context, contact),
                        );
                      }, childCount: filtered.length),
                    ),
                  ),
              ],
            );
          },
        ),
  );

  Future<void> _editContact(
    BuildContext context,
    BusinessContactModel contact,
  ) async {
    final user = await ref.read(currentUserProvider.future);
    if (!mounted || user == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('انتهت الجلسة؛ سجّل الدخول مجدداً.')),
        );
      }
      return;
    }
    if (contact.ownerId != user.id) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('لا تملك صلاحية تعديل جهة الاتصال هذه.')),
      );
      return;
    }
    final values = await showDialog<_ContactEditValues>(
      context: context,
      builder: (_) => _ContactEditDialog(contact: contact),
    );
    if (values == null || !mounted) return;
    setState(() => editingContactId = contact.id);
    try {
      final latestUser = await ref.read(currentUserProvider.future);
      if (latestUser == null || latestUser.id != contact.ownerId) {
        throw StateError('لا تملك صلاحية تعديل جهة الاتصال هذه.');
      }
      await LocalDataScope.of(context).contacts.update(
        BusinessContactModel(
          id: contact.id,
          ownerId: latestUser.id,
          name: values.name,
          company: values.company,
          email: values.email,
          phone: values.phone,
          source: contact.source,
          consentedAt: contact.consentedAt,
          createdAt: contact.createdAt,
          updatedAt: DateTime.now().toUtc(),
        ),
      );
      ref.invalidate(contactsProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('تم تعديل جهة الاتصال.')));
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('تعذر تعديل جهة الاتصال: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => editingContactId = null);
    }
  }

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
    setState(() => deletingContactId = contact.id);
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
    } finally {
      if (mounted) setState(() => deletingContactId = null);
    }
  }
}

class _ContactCard extends StatelessWidget {
  const _ContactCard({
    required this.contact,
    required this.editing,
    required this.onEdit,
    required this.onDelete,
  });
  final BusinessContactModel contact;
  final bool editing;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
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
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            onPressed: onEdit,
            icon: editing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.edit_outlined),
            tooltip: 'تعديل',
          ),
          IconButton(
            onPressed: onDelete,
            icon: const Icon(Icons.delete_outline),
            tooltip: 'حذف',
          ),
        ],
      ),
    ),
  );
}

final class _ContactEditValues {
  const _ContactEditValues({
    required this.name,
    required this.company,
    required this.email,
    required this.phone,
  });
  final String name;
  final String company;
  final String email;
  final String phone;
}

class _ContactEditDialog extends StatefulWidget {
  const _ContactEditDialog({required this.contact});
  final BusinessContactModel contact;

  @override
  State<_ContactEditDialog> createState() => _ContactEditDialogState();
}

class _ContactEditDialogState extends State<_ContactEditDialog> {
  late final TextEditingController nameController = TextEditingController(
    text: widget.contact.name,
  );
  late final TextEditingController companyController = TextEditingController(
    text: widget.contact.company,
  );
  late final TextEditingController emailController = TextEditingController(
    text: widget.contact.email,
  );
  late final TextEditingController phoneController = TextEditingController(
    text: widget.contact.phone,
  );
  final formKey = GlobalKey<FormState>();

  @override
  void dispose() {
    nameController.dispose();
    companyController.dispose();
    emailController.dispose();
    phoneController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('تعديل جهة الاتصال'),
    content: Form(
      key: formKey,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: nameController,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'الاسم'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'أدخل اسم جهة الاتصال.'
                  : null,
            ),
            TextFormField(
              controller: companyController,
              decoration: const InputDecoration(labelText: 'الجهة'),
            ),
            TextFormField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'البريد الإلكتروني'),
              validator: (value) {
                if (value == null || value.trim().isEmpty) return null;
                return InputValidators.email(value);
              },
            ),
            TextFormField(
              controller: phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'الهاتف'),
            ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        onPressed: () {
          if (!(formKey.currentState?.validate() ?? false)) return;
          Navigator.pop(
            context,
            _ContactEditValues(
              name: nameController.text.trim(),
              company: companyController.text.trim(),
              email: emailController.text.trim(),
              phone: phoneController.text.trim(),
            ),
          );
        },
        child: const Text('حفظ'),
      ),
    ],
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
        error: (e, _) => ErrorView(
          message: 'تعذر قراءة عمليات الحضور المحلية. أعد المحاولة.',
          onRetry: () =>
              ref.invalidate(organizerAttendanceLogProvider(event.id)),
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
                    trailing: Text(_formatTime(record.checkedInAt)),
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
        error: (e, _) => ErrorView(
          message: 'تعذر قراءة التقييمات المحلية. أعد المحاولة.',
          onRetry: () => ref.invalidate(
            localEventReportProvider(ReportQuery(eventId: eventId)),
          ),
        ),
        data: (report) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            DesignCard(
              child: Row(
                children: [
                  if (report.ratingCount == 0)
                    const Expanded(
                      child: Text(
                        'لا توجد تقييمات محلية بعد.',
                        style: TextStyle(color: AppColors.muted),
                      ),
                    )
                  else ...[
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
                      '${report.ratingCount} تقييم محلي\n${_starsForRating(report.averageRating)}',
                      style: const TextStyle(
                        color: AppColors.accent,
                        fontSize: 18,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'يعكس هذا المتوسط سجلات SQLite الموجودة على هذا الجهاز فقط. لا تُرسل التقييمات إلى خادم ولا تتزامن مع أجهزة أخرى.',
              style: TextStyle(color: AppColors.muted),
            ),
          ],
        ),
      );
}

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final signingOut = ref.watch(authControllerProvider).isLoading;
    final preferences = ref.watch(appPreferencesProvider);
    return PageScaffold(
      title: 'الإعدادات',
      header: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          Text(
            'خصص مظهر التطبيق، التذكيرات، وإعدادات حفظ ومزامنة بياناتك.',
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: AppColors.muted),
          ),
          const SizedBox(height: 20),
          const DesignSectionTitle('المظهر وإمكانية الوصول'),
          const SizedBox(height: 8),
          preferences.when(
            loading: () => const DesignCard(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                title: Text('جارٍ تحميل تفضيلات التطبيق'),
              ),
            ),
            error: (error, _) => DesignCard(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(
                  Icons.error_outline,
                  color: AppColors.danger,
                ),
                title: const Text('تعذر تحميل التفضيلات'),
                subtitle: Text(error.toString()),
                trailing: TextButton(
                  onPressed: () => ref.invalidate(appPreferencesProvider),
                  child: const Text('إعادة المحاولة'),
                ),
              ),
            ),
            data: (preferences) => DesignCard(
              child: Column(
                children: [
                  DropdownButtonFormField<AppThemeChoice>(
                    initialValue: preferences.theme,
                    decoration: const InputDecoration(
                      labelText: 'نمط الألوان',
                      prefixIcon: Icon(Icons.palette_outlined),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: AppThemeChoice.system,
                        child: Text('حسب إعداد الجهاز'),
                      ),
                      DropdownMenuItem(
                        value: AppThemeChoice.light,
                        child: Text('فاتح'),
                      ),
                      DropdownMenuItem(
                        value: AppThemeChoice.dark,
                        child: Text('داكن'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      _savePreferences(
                        context,
                        ref,
                        preferences.copyWith(theme: value),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: preferences.fontFamily,
                    decoration: const InputDecoration(
                      labelText: 'نوع الخط',
                      prefixIcon: Icon(Icons.font_download_outlined),
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: AppFontFamilies.arabic,
                        child: Text('Noto Sans Arabic'),
                      ),
                      DropdownMenuItem(
                        value: AppFontFamilies.roboto,
                        child: Text('Roboto'),
                      ),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      _savePreferences(
                        context,
                        ref,
                        preferences.copyWith(fontFamily: value),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<double>(
                    initialValue: preferences.textScale,
                    decoration: const InputDecoration(
                      labelText: 'حجم النص',
                      prefixIcon: Icon(Icons.format_size),
                    ),
                    items: const [
                      DropdownMenuItem(value: 0.9, child: Text('صغير')),
                      DropdownMenuItem(value: 1, child: Text('عادي')),
                      DropdownMenuItem(value: 1.15, child: Text('كبير')),
                      DropdownMenuItem(value: 1.3, child: Text('كبير جداً')),
                    ],
                    onChanged: (value) {
                      if (value == null) return;
                      _savePreferences(
                        context,
                        ref,
                        preferences.copyWith(textScale: value),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () => _savePreferences(
                        context,
                        ref,
                        const AppPreferences(
                          syncEnabled: CloudFeatureFlags.syncEnabled,
                        ),
                      ),
                      icon: const Icon(Icons.restart_alt),
                      label: const Text('إعادة ضبط التفضيلات'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          const DesignSectionTitle('المزامنة'),
          const SizedBox(height: 8),
          preferences.when(
            loading: () => const DesignCard(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('جارٍ تحميل إعداد المزامنة'),
              ),
            ),
            error: (_, _) => const DesignCard(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('تعذر تحميل إعداد المزامنة'),
              ),
            ),
            data: (preferences) => DesignCard(
              child: Column(
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: preferences.syncEnabled,
                    onChanged: CloudFeatureFlags.syncEnabled
                        ? (enabled) => _savePreferences(
                            context,
                            ref,
                            preferences.copyWith(syncEnabled: enabled),
                          )
                        : null,
                    title: const Text('مزامنة البيانات مع Firebase'),
                    subtitle: Text(
                      CloudFeatureFlags.syncEnabled
                          ? preferences.syncEnabled
                                ? 'مفعلة؛ تبقى البيانات المحلية متاحة دون اتصال.'
                                : 'متوقفة؛ التغييرات تبقى على هذا الجهاز.'
                          : 'المزامنة غير مفعلة في نسخة التطبيق الحالية.',
                    ),
                    secondary: const Icon(
                      Icons.cloud_sync_outlined,
                      color: AppColors.brand,
                    ),
                  ),
                  if (preferences.lastSyncAt != null)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Padding(
                        padding: const EdgeInsetsDirectional.only(
                          start: 48,
                          bottom: 8,
                        ),
                        child: Text(
                          'آخر مزامنة ناجحة: ${_formatSyncTime(preferences.lastSyncAt!)}',
                          style: const TextStyle(color: AppColors.muted),
                        ),
                      ),
                    ),
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: OutlinedButton.icon(
                      onPressed: preferences.syncEnabled
                          ? () => _syncNow(context, ref)
                          : null,
                      icon: const Icon(Icons.sync),
                      label: const Text('مزامنة الآن'),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          const DesignSectionTitle('التذكيرات'),
          const SizedBox(height: 8),
          DesignCard(
            child: ref
                .watch(notificationsEnabledProvider)
                .when(
                  loading: () => const ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    title: Text('جارٍ تطبيق إعداد التذكيرات'),
                    subtitle: Text(
                      'انتظر حتى يكتمل حفظ التغيير على هذا الجهاز.',
                    ),
                  ),
                  error: (_, _) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.error_outline,
                      color: AppColors.danger,
                    ),
                    title: const Text('تعذر تحميل إعداد التذكيرات'),
                    subtitle: const Text(
                      'تعذر تطبيق الإعداد أو تأكيده. أعد قراءة القيمة المحفوظة.',
                    ),
                    trailing: TextButton(
                      onPressed: () =>
                          ref.invalidate(notificationsEnabledProvider),
                      child: const Text('إعادة القراءة'),
                    ),
                  ),
                  data: (enabled) => SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: enabled,
                    onChanged: (value) async => ref
                        .read(notificationsEnabledProvider.notifier)
                        .setEnabled(value),
                    title: const Text('تذكيرات الفعاليات والجلسات'),
                    subtitle: const Text('إشعارات محلية على هذا الجهاز فقط'),
                    secondary: const Icon(
                      Icons.notifications_active_outlined,
                      color: AppColors.brand,
                    ),
                  ),
                ),
          ),
          const SizedBox(height: 20),
          const DesignSectionTitle('البيانات والخصوصية'),
          const SizedBox(height: 8),
          DesignCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.phonelink_lock_outlined, color: AppColors.brand),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'بياناتك محفوظة محلياً',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    StatusPill(
                      label: 'على هذا الجهاز',
                      color: AppColors.success,
                      icon: Icons.phone_android,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                const Text(
                  'تُحفظ بيانات الفعاليات والتذاكر والحضور محلياً؛ وتُزامن مع Firebase فقط عند تفعيل المزامنة وتوفر الاتصال.',
                  style: TextStyle(color: AppColors.muted),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () =>
                        Navigator.pushNamed(context, AppRoutes.offlineStatus),
                    icon: const Icon(Icons.storage_outlined),
                    label: const Text('عرض تفاصيل التخزين المحلي'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const DesignSectionTitle('الحساب'),
          const SizedBox(height: 8),
          DesignCard(
            child: ref
                .watch(currentUserProvider)
                .when(
                  loading: () => const ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    title: Text('جارٍ تحميل الحساب المحلي'),
                  ),
                  error: (_, _) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(
                      Icons.error_outline,
                      color: AppColors.danger,
                    ),
                    title: const Text('تعذر تحميل بيانات الحساب'),
                    trailing: TextButton(
                      onPressed: () => ref.invalidate(currentUserProvider),
                      child: const Text('إعادة المحاولة'),
                    ),
                  ),
                  data: (user) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const CircleAvatar(
                      child: Icon(Icons.person_outline),
                    ),
                    title: Text(user?.name ?? 'لا يوجد حساب نشط'),
                    subtitle: Text(
                      user == null
                          ? 'جلسة محلية'
                          : '${user.email} • ${_roleLabel(user.role)} • ${_cloudAccountStatus()}',
                    ),
                  ),
                ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.danger,
              side: BorderSide(color: AppColors.danger.withValues(alpha: .55)),
              minimumSize: const Size.fromHeight(50),
            ),
            onPressed: signingOut ? null : () => _signOut(context, ref),
            icon: signingOut
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.logout),
            label: Text(
              signingOut
                  ? 'جارٍ إنهاء الجلسة...'
                  : 'تسجيل الخروج من هذا الجهاز',
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'سيبقى التخزين المحلي على الجهاز بعد تسجيل الخروج.',
            textAlign: TextAlign.center,
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Future<void> _savePreferences(
    BuildContext context,
    WidgetRef ref,
    AppPreferences value,
  ) async {
    try {
      await ref.read(appPreferencesProvider.notifier).savePreferences(value);
    } on Object catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذر حفظ الإعداد: $error')));
      }
    }
  }

  Future<void> _syncNow(BuildContext context, WidgetRef ref) async {
    try {
      if (!CloudFeatureFlags.enabled || Firebase.apps.isEmpty) {
        throw StateError('خدمات Firebase غير متاحة في هذه النسخة.');
      }
      if (!(await ref.read(appPreferencesProvider.future)).syncEnabled) {
        throw StateError('فعّل المزامنة أولاً من إعداداتها.');
      }
      final user = await ref.read(currentUserProvider.future);
      if (user == null ||
          firebase_auth.FirebaseAuth.instance.currentUser?.uid != user.id) {
        throw StateError('سجّل الدخول بحساب Firebase قبل المزامنة.');
      }
      final data = await ref.read(localAppDataProvider.future);
      await CloudSyncService(data.database).syncAll(user: user);
      await ref.read(appPreferencesProvider.notifier).markSyncCompleted();
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('اكتملت المزامنة بنجاح.')));
      }
    } on Object catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذرت المزامنة: $error')));
      }
    }
  }

  static String _formatSyncTime(DateTime value) {
    final local = value.toLocal();
    final hour = local.hour.toString().padLeft(2, '0');
    final minute = local.minute.toString().padLeft(2, '0');
    return '${local.day}/${local.month}/${local.year} $hour:$minute';
  }

  static String _roleLabel(String role) => switch (role) {
    'participant' => 'مشارك',
    'organizer' => 'منظم',
    'admin' => 'مدير',
    _ => 'مستخدم',
  };

  static String _cloudAccountStatus() {
    if (!CloudFeatureFlags.enabled || Firebase.apps.isEmpty) {
      return 'محلي فقط';
    }
    final cloudUser = firebase_auth.FirebaseAuth.instance.currentUser;
    return cloudUser == null ? 'غير مسجل سحابياً' : 'متصل سحابياً';
  }

  Future<void> _signOut(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('تسجيل الخروج؟'),
        content: const Text(
          'ستبقى بيانات الحساب محفوظة محلياً على هذا الجهاز، وسيتم إنهاء الجلسة الحالية فقط.',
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
    try {
      await ref.read(authControllerProvider.notifier).signOut();
      if (context.mounted) {
        Navigator.of(context)
            .pushNamedAndRemoveUntil(AppRoutes.splash, (_) => false);
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذر إنهاء الجلسة. أعد المحاولة.')),
        );
      }
    }
  }
}

class OfflineStatusPage extends ConsumerWidget {
  const OfflineStatusPage({super.key});

  bool get _cloudAccountConnected {
    if (!CloudFeatureFlags.enabled || Firebase.apps.isEmpty) return false;
    return firebase_auth.FirebaseAuth.instance.currentUser != null;
  }

  Future<void> _syncNow(BuildContext context, WidgetRef ref) async {
    if (!(await ref.read(appPreferencesProvider.future)).syncEnabled) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('المزامنة متوقفة من الإعدادات.')),
        );
      }
      return;
    }
    final user = await ref.read(currentUserProvider.future);
    if (user == null) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('سجّل حساباً سحابياً قبل المزامنة.')),
        );
      }
      return;
    }
    if (firebase_auth.FirebaseAuth.instance.currentUser?.uid != user.id) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('سجّل الدخول بحساب Firebase قبل المزامنة.'),
          ),
        );
      }
      return;
    }
    try {
      final data = await ref.read(localAppDataProvider.future);
      await CloudSyncService(data.database).syncAll(user: user);
      await ref.read(appPreferencesProvider.notifier).markSyncCompleted();
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('اكتملت المزامنة بنجاح.')));
      }
    } on Object catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('تعذرت المزامنة: $error')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider).valueOrNull;
    final events = ref.watch(eventsProvider);
    final syncEnabled =
        ref.watch(appPreferencesProvider).valueOrNull?.syncEnabled ?? false;
    return PageScaffold(
      title: 'حالة البيانات المحلية',
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          DesignCard(
            child: Column(
              children: [
                StatusPill(
                  label: _cloudAccountConnected
                      ? 'حساب سحابي متصل — SQLite متاح Offline'
                      : 'تعمل الميزات محلياً — لا توجد جلسة سحابية',
                  color: _cloudAccountConnected
                      ? AppColors.success
                      : AppColors.warning,
                  icon: _cloudAccountConnected
                      ? Icons.cloud_done_outlined
                      : Icons.phone_android,
                ),
                const SizedBox(height: 14),
                Text(
                  syncEnabled
                      ? 'SQLite هي مصدر التشغيل المحلي، وتُستخدم Firebase للمصادقة والمزامنة الاختيارية عند الاتصال. يبقى التطبيق وظيفياً Offline-First.'
                      : 'SQLite هي مصدر البيانات المحلي؛ المزامنة السحابية متوقفة من إعدادات التطبيق.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 14),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('الحساب المحلي الحالي'),
                  trailing: Text(user?.name ?? 'غير مسجل'),
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('الفعاليات المتاحة لهذا الحساب'),
                  trailing: events.when(
                    loading: () => const SizedBox.square(
                      dimension: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                    error: (_, _) => const Text('تعذر القراءة'),
                    data: (items) => Text('${items.length}'),
                  ),
                ),
                const ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text('نقل البيانات إلى جهاز آخر'),
                  subtitle: Text(
                    'المزامنة متاحة لحساب Firebase مؤكد فقط؛ تتزامن الفعاليات العامة والجلسات ومجال الحساب. لا تنقل رموز حضور خادمية موثوقة بعد.',
                  ),
                ),
                if (syncEnabled)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: FilledButton.icon(
                      onPressed: () => _syncNow(context, ref),
                      icon: const Icon(Icons.sync),
                      label: const Text('مزامنة الآن'),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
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
            message: 'تعذر البحث في الفعاليات المحلية. أعد المحاولة.',
            onRetry: () => ref.invalidate(eventsProvider),
          ),
          data: (events) {
            final normalizedQuery = query.trim().toLowerCase();
            final filtered = events
                .where(
                  (event) =>
                      normalizedQuery.isEmpty ||
                      '${event.title} ${event.displayLocation} ${event.description} ${event.organizingEntity} ${event.purpose} ${event.targetAudience} ${event.objectives.join(' ')} ${event.tracks.join(' ')}'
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
        error: (_, __) => Card(
          child: ListTile(
            leading: const Icon(Icons.error_outline, color: AppColors.danger),
            title: const Text('تعذر تحميل بيانات التذكير'),
            subtitle: const Text('بيانات الفعالية غير متاحة محلياً.'),
            trailing: IconButton(
              tooltip: 'إعادة المحاولة',
              onPressed: () => ref.invalidate(ticketEventProvider(ticket)),
              icon: const Icon(Icons.refresh),
            ),
          ),
        ),
        data: (event) => event == null
            ? const Card(
                child: ListTile(
                  leading: Icon(Icons.event_busy, color: AppColors.muted),
                  title: Text('بيانات الفعالية غير متاحة'),
                ),
              )
            : !event.startsAt.isAfter(DateTime.now().toUtc())
            ? const SizedBox.shrink()
            : Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: AppColors.accent,
                    child: Icon(Icons.notifications, color: Colors.white),
                  ),
                  title: Text('تذكير: ${event.title}'),
                  subtitle: Text(
                    'تذكرة ${_ticketStatusLabel(ticket.status)} • ${_formatArabicDate(event.startsAt)}',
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

String _starsForRating(double rating) {
  final rounded = rating.round().clamp(0, 5);
  return '${'★' * rounded}${'☆' * (5 - rounded)}';
}

String _formatTime(DateTime value) {
  final local = value.toLocal();
  return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
}

String _formatArabicDate(DateTime value) {
  const months = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];
  final local = value.toLocal();
  return '${local.day} ${months[local.month - 1]} ${local.year}';
}
