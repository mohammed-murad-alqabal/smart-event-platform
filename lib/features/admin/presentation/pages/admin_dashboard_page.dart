import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../features/auth/domain/entities/user.dart';
import '../../../../features/events/domain/entities/event.dart';
import '../../../../core/utils/input_validators.dart';
import '../../../../core/cloud/cloud_feature_flags.dart';
import '../../../../core/cloud/cloud_callable_service.dart';
import '../../../../shared/widgets/state_views.dart';
import '../../../../shared/widgets/ui_components.dart';

class AdminDashboardPage extends ConsumerWidget {
  const AdminDashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final user = ref.watch(currentUserProvider);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: user.when(
        loading: () => const Scaffold(body: LoadingView()),
        error: (error, _) => Scaffold(
          body: ErrorView(
            message: _message(error),
            onRetry: () => ref.invalidate(currentUserProvider),
          ),
        ),
        data: (actor) {
          if (actor?.role != 'admin') {
            return const Scaffold(
              body: ErrorView(message: 'هذه الشاشة متاحة للمدير فقط.'),
            );
          }
          return DefaultTabController(
            length: 2,
            child: Scaffold(
              appBar: AppBar(
                title: const Text('إدارة النظام'),
                backgroundColor: AppColors.brand,
                foregroundColor: Colors.white,
                actions: [
                  IconButton(
                    tooltip: 'التقارير المحلية',
                    onPressed: () =>
                        Navigator.pushNamed(context, AppRoutes.localReports),
                    icon: const Icon(Icons.bar_chart_outlined),
                  ),
                  IconButton(
                    tooltip: 'إدارة الفعاليات والجلسات',
                    onPressed: () =>
                        Navigator.pushNamed(context, AppRoutes.organizer),
                    icon: const Icon(Icons.event_available_outlined),
                  ),
                ],
                bottom: const TabBar(
                  isScrollable: false,
                  labelColor: Colors.white,
                  unselectedLabelColor: Colors.white70,
                  indicatorColor: Colors.white,
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicatorWeight: 3,
                  dividerColor: Colors.transparent,
                  labelPadding: EdgeInsets.symmetric(horizontal: 8),
                  tabs: [
                    Tab(
                      height: 68,
                      icon: Icon(Icons.people_outline),
                      text: 'المستخدمون',
                    ),
                    Tab(
                      height: 68,
                      icon: Icon(Icons.event_outlined),
                      text: 'الفعاليات',
                    ),
                  ],
                ),
              ),
              body: const TabBarView(
                children: [AdminUsersView(), AdminEventsView()],
              ),
            ),
          );
        },
      ),
    );
  }
}

class AdminUsersView extends ConsumerWidget {
  const AdminUsersView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final users = ref.watch(adminUsersProvider);
    return Column(
      children: [
        const OfflineBanner(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  CloudFeatureFlags.enabled
                      ? 'المستخدمون السحابيون'
                      : 'المستخدمون المحليون',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'إضافة مستخدم',
                onPressed: () => _showCreateUser(context, ref),
                icon: const Icon(Icons.person_add_alt_1),
              ),
              IconButton(
                tooltip: 'تحديث',
                onPressed: () => ref.invalidate(adminUsersProvider),
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
        ),
        Expanded(
          child: users.when(
            loading: () => const LoadingView(),
            error: (error, _) => ErrorView(
              message: _message(error),
              onRetry: () => ref.invalidate(adminUsersProvider),
            ),
            data: (items) => items.isEmpty
                ? const EmptyView(message: 'لا يوجد مستخدمون محليون.')
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) =>
                        _UserTile(user: items[index]),
                  ),
          ),
        ),
      ],
    );
  }

  Future<void> _showCreateUser(BuildContext context, WidgetRef ref) async {
    final values = await showDialog<_CreateUserValues>(
      context: context,
      builder: (dialogContext) => const _CreateUserDialog(),
    );
    if (values == null || !context.mounted) return;
    if (CloudFeatureFlags.enabled) {
      try {
        await const CloudCallableService().createManagedUser(
          name: values.name,
          email: values.email,
          phone: values.phone,
          password: values.password,
          role: values.role,
        );
        if (context.mounted) {
          ref.invalidate(adminUsersProvider);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم إنشاء الحساب السحابي وتعيين دوره الموثوق.'),
            ),
          );
        }
      } on CloudCallableFailure catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(error.message)));
        }
      }
      return;
    }
    await _run(
      context,
      ref,
      () => ref
          .read(adminControllerProvider.notifier)
          .createUser(
            name: values.name,
            email: values.email,
            phone: values.phone,
            password: values.password,
            role: values.role,
          ),
    );
  }
}

final class _CreateUserValues {
  const _CreateUserValues({
    required this.name,
    required this.email,
    required this.phone,
    required this.password,
    required this.role,
  });

  final String name;
  final String email;
  final String phone;
  final String password;
  final String role;
}

class _CreateUserDialog extends StatefulWidget {
  const _CreateUserDialog();

  @override
  State<_CreateUserDialog> createState() => _CreateUserDialogState();
}

class _CreateUserDialogState extends State<_CreateUserDialog> {
  final formKey = GlobalKey<FormState>();
  final nameController = TextEditingController();
  final emailController = TextEditingController();
  final phoneController = TextEditingController();
  final passwordController = TextEditingController();
  String role = 'participant';

  @override
  void dispose() {
    nameController.dispose();
    emailController.dispose();
    phoneController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('إضافة مستخدم'),
    content: Form(
      key: formKey,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextFormField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'الاسم الكامل'),
              validator: (value) => value == null || value.trim().isEmpty
                  ? 'أدخل الاسم الكامل.'
                  : null,
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: emailController,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'البريد الإلكتروني'),
              validator: InputValidators.email,
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'رقم الهاتف'),
            ),
            const SizedBox(height: 10),
            TextFormField(
              controller: passwordController,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'كلمة المرور'),
              validator: InputValidators.password,
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(
              initialValue: role,
              decoration: const InputDecoration(labelText: 'الدور'),
              items: const [
                DropdownMenuItem(value: 'participant', child: Text('مشارك')),
                DropdownMenuItem(value: 'organizer', child: Text('منظم')),
                DropdownMenuItem(value: 'admin', child: Text('مدير')),
              ],
              onChanged: (value) => setState(() => role = value ?? role),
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
      ElevatedButton(
        onPressed: () {
          if (!(formKey.currentState?.validate() ?? false)) return;
          Navigator.pop(
            context,
            _CreateUserValues(
              name: nameController.text,
              email: emailController.text,
              phone: phoneController.text,
              password: passwordController.text,
              role: role,
            ),
          );
        },
        child: const Text('إنشاء'),
      ),
    ],
  );
}

class _UserTile extends ConsumerWidget {
  const _UserTile({required this.user});
  final User user;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card(
    child: ListTile(
      leading: CircleAvatar(
        child: Text(user.name.isEmpty ? '?' : user.name.substring(0, 1)),
      ),
      title: Text(user.name),
      subtitle: Text('${user.email}\nالدور: ${_roleLabel(user.role)}'),
      isThreeLine: true,
      trailing: PopupMenuButton<String>(
        onSelected: (value) async {
          if (value == 'edit') await _editUser(context, ref, user);
          if (value == 'delete') await _deleteUser(context, ref, user);
        },
        itemBuilder: (_) => const [
          PopupMenuItem(value: 'edit', child: Text('تعديل المستخدم')),
          PopupMenuItem(value: 'delete', child: Text('حذف المستخدم')),
        ],
      ),
    ),
  );

  Future<void> _editUser(BuildContext context, WidgetRef ref, User user) async {
    final name = TextEditingController(text: user.name);
    final email = TextEditingController(text: user.email);
    var role = user.role;
    final result = await showDialog<User>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('تعديل المستخدم'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: name,
                  decoration: const InputDecoration(labelText: 'الاسم'),
                ),
                TextField(
                  controller: email,
                  decoration: const InputDecoration(
                    labelText: 'البريد الإلكتروني',
                  ),
                ),
                DropdownButtonFormField<String>(
                  initialValue: role,
                  decoration: const InputDecoration(labelText: 'الدور'),
                  items: const [
                    DropdownMenuItem(
                      value: 'participant',
                      child: Text('مشارك'),
                    ),
                    DropdownMenuItem(value: 'organizer', child: Text('منظم')),
                    DropdownMenuItem(value: 'admin', child: Text('مدير')),
                  ],
                  onChanged: (value) => setState(() => role = value ?? role),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('إلغاء'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pop(
                dialogContext,
                User(
                  id: user.id,
                  name: name.text.trim(),
                  email: email.text.trim(),
                  phone: user.phone,
                  role: role,
                  createdAt: user.createdAt,
                ),
              ),
              child: const Text('حفظ'),
            ),
          ],
        ),
      ),
    );
    name.dispose();
    email.dispose();
    if (result == null || !context.mounted) return;
    if (CloudFeatureFlags.enabled) {
      try {
        await const CloudCallableService().setUserRole(
          uid: result.id,
          role: result.role,
        );
        if (context.mounted) {
          ref.invalidate(adminUsersProvider);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم تحديث الدور السحابي الموثوق.')),
          );
        }
      } on CloudCallableFailure catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(error.message)));
        }
      }
      return;
    }
    await _run(
      context,
      ref,
      () => ref.read(adminControllerProvider.notifier).updateUser(result),
    );
  }

  Future<void> _deleteUser(
    BuildContext context,
    WidgetRef ref,
    User user,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('حذف المستخدم؟'),
        content: Text('سيُحذف ${user.name} من قاعدة البيانات المحلية.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('إلغاء'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    if (CloudFeatureFlags.enabled) {
      try {
        await const CloudCallableService().deleteManagedUser(uid: user.id);
        if (context.mounted) {
          ref.invalidate(adminUsersProvider);
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('تم عزل حساب المستخدم من السحابة.')),
          );
        }
      } on CloudCallableFailure catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text(error.message)));
        }
      }
      return;
    }
    await _run(
      context,
      ref,
      () => ref.read(adminControllerProvider.notifier).deleteUser(user.id),
    );
  }
}

class AdminEventsView extends ConsumerWidget {
  const AdminEventsView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final events = ref.watch(adminEventsProvider);
    return Column(
      children: [
        const OfflineBanner(),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'كل الفعاليات المحلية',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              IconButton(
                tooltip: 'تحديث',
                onPressed: () => ref.invalidate(adminEventsProvider),
                icon: const Icon(Icons.refresh),
              ),
              IconButton(
                tooltip: 'إضافة فعالية',
                onPressed: () async {
                  await Navigator.pushNamed(context, AppRoutes.createEvent);
                  if (context.mounted) ref.invalidate(adminEventsProvider);
                },
                icon: const Icon(Icons.add_circle_outline),
              ),
            ],
          ),
        ),
        Expanded(
          child: events.when(
            loading: () => const LoadingView(),
            error: (error, _) => ErrorView(
              message: _message(error),
              onRetry: () => ref.invalidate(adminEventsProvider),
            ),
            data: (items) => items.isEmpty
                ? const EmptyView(message: 'لا توجد فعاليات محلية.')
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: items.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, index) => _EventTile(event: items[index]),
                  ),
          ),
        ),
      ],
    );
  }
}

class _EventTile extends ConsumerWidget {
  const _EventTile({required this.event});
  final Event event;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            event.title,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 6),
          Text('${event.displayLocation} • ${event.capacity} مقعد'),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<String>(
                  initialValue: event.status,
                  decoration: const InputDecoration(labelText: 'الحالة'),
                  items: const [
                    DropdownMenuItem(value: 'draft', child: Text('مسودة')),
                    DropdownMenuItem(value: 'active', child: Text('نشطة')),
                    DropdownMenuItem(value: 'completed', child: Text('مكتملة')),
                    DropdownMenuItem(value: 'archived', child: Text('مؤرشفة')),
                  ],
                  onChanged: (value) async {
                    if (value == null || value == event.status) return;
                    await _run(
                      context,
                      ref,
                      () => ref
                          .read(adminControllerProvider.notifier)
                          .updateEventStatus(event.id, value),
                    );
                  },
                ),
              ),
              IconButton(
                tooltip: 'حذف الفعالية',
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (dialogContext) => AlertDialog(
                      title: const Text('حذف الفعالية؟'),
                      content: Text(
                        'سيتم حذف «${event.title}» وسجلاتها المحلية التابعة.',
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialogContext, false),
                          child: const Text('إلغاء'),
                        ),
                        ElevatedButton(
                          onPressed: () => Navigator.pop(dialogContext, true),
                          child: const Text('حذف'),
                        ),
                      ],
                    ),
                  );
                  if (ok == true && context.mounted)
                    await _run(
                      context,
                      ref,
                      () => ref
                          .read(adminControllerProvider.notifier)
                          .deleteEvent(event.id),
                    );
                },
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ],
      ),
    ),
  );
}

Future<void> _run(
  BuildContext context,
  WidgetRef ref,
  Future<void> Function() action,
) async {
  try {
    await action();
    ref.invalidate(adminUsersProvider);
    ref.invalidate(adminEventsProvider);
    if (context.mounted)
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('تم حفظ التغيير محلياً.')));
  } catch (error) {
    if (context.mounted)
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(_message(error))));
  }
}

String _message(Object error) =>
    error.toString().replaceFirst('Bad state: ', '');
String _roleLabel(String role) => switch (role) {
  'participant' => 'مشارك',
  'organizer' => 'منظم',
  'admin' => 'مدير',
  _ => role,
};
