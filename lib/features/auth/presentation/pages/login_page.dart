import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../core/utils/input_validators.dart';
import '../../../../core/cloud/cloud_feature_flags.dart';
import '../../../../core/cloud/cloud_callable_service.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final emailController = TextEditingController();
  final passwordController = TextEditingController();
  bool loading = false;
  bool showPassword = false;
  String? errorMessage;

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  String _destinationFor(String role) => switch (role) {
    'admin' => AppRoutes.admin,
    'organizer' => AppRoutes.organizer,
    _ => AppRoutes.home,
  };

  Future<void> _continue() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      loading = true;
      errorMessage = null;
    });
    try {
      final user = await ref
          .read(authControllerProvider.notifier)
          .signIn(
            email: emailController.text,
            password: passwordController.text,
          );
      if (!mounted) return;
      Navigator.of(context)
          .pushNamedAndRemoveUntil(_destinationFor(user.role), (_) => false);
    } catch (error) {
      if (mounted) {
        setState(() => errorMessage = _message(error));
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _resetPassword() async {
    final email = emailController.text.trim();
    if (email.isEmpty) {
      setState(() {
        errorMessage = 'أدخل البريد الإلكتروني أولاً لإرسال رابط الاستعادة.';
      });
      return;
    }
    try {
      await ref.read(authControllerProvider.notifier).sendPasswordReset(email);
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('تم إرسال رابط الاستعادة'),
          content: Text('تحقق من بريد $email واتبع تعليمات Firebase.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('حسناً'),
            ),
          ],
        ),
      );
    } catch (error) {
      if (mounted) {
        setState(() => errorMessage = _message(error));
      }
    }
  }

  Future<void> _bootstrapFirstAdmin() async {
    final bootstrapSecret = CloudFeatureFlags.useFirebaseEmulators
        ? ''
        : await showDialog<String>(
            context: context,
            builder: (context) => const _AdminBootstrapDialog(),
          );
    if (bootstrapSecret == null || !mounted) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      loading = true;
      errorMessage = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .signIn(
            email: emailController.text,
            password: passwordController.text,
          );
      if (!mounted) return;
      await const CloudCallableService().bootstrapFirstAdmin(
        bootstrapSecret: bootstrapSecret,
      );
      await ref
          .read(authControllerProvider.notifier)
          .signIn(
            email: emailController.text,
            password: passwordController.text,
          );
      ref.invalidate(currentUserProvider);
      await Future<void>.delayed(Duration.zero);
      final refreshed = await ref.read(currentUserProvider.future);
      if (!mounted) return;
      Navigator.of(context).pushNamedAndRemoveUntil(
        refreshed?.role == 'admin' ? AppRoutes.admin : AppRoutes.home,
        (_) => false,
      );
    } on CloudCallableFailure catch (error) {
      if (mounted) setState(() => errorMessage = error.message);
    } catch (error) {
      if (mounted) {
        setState(() => errorMessage = _message(error));
      }
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _continueAsGuest() async {
    setState(() {
      loading = true;
      errorMessage = null;
    });
    try {
      final user = await ref
          .read(authControllerProvider.notifier)
          .signInAsGuest();
      if (!mounted) return;
      Navigator.of(context)
          .pushNamedAndRemoveUntil(_destinationFor(user.role), (_) => false);
    } catch (error) {
      if (mounted) setState(() => errorMessage = _message(error));
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  String _message(Object error) =>
      error.toString().replaceFirst('Bad state: ', '');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      body: SafeArea(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              children: [
                const _BrandHeader(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 480),
                    child: _LoginCard(
                      formKey: _formKey,
                      emailController: emailController,
                      passwordController: passwordController,
                      loading: loading,
                      showPassword: showPassword,
                      errorMessage: errorMessage,
                      onTogglePassword: () =>
                          setState(() => showPassword = !showPassword),
                      onResetPassword: _resetPassword,
                      onSubmit: _continue,
                      onGuest: _continueAsGuest,
                      onBootstrapAdmin: CloudFeatureFlags.enabled
                          ? _bootstrapFirstAdmin
                          : null,
                      onRegister: () =>
                          Navigator.pushNamed(context, AppRoutes.register),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AdminBootstrapDialog extends StatefulWidget {
  const _AdminBootstrapDialog();

  @override
  State<_AdminBootstrapDialog> createState() => _AdminBootstrapDialogState();
}

class _AdminBootstrapDialogState extends State<_AdminBootstrapDialog> {
  final _secretController = TextEditingController();

  @override
  void dispose() {
    _secretController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('إعداد المدير الأول'),
    content: TextField(
      controller: _secretController,
      obscureText: true,
      autofocus: true,
      decoration: const InputDecoration(
        labelText: 'رمز التهيئة السري',
        helperText: 'يُطلب من مسؤول Firebase الذي أعدّ المشروع.',
      ),
      onSubmitted: (value) {
        if (value.trim().isNotEmpty) Navigator.pop(context, value.trim());
      },
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('إلغاء'),
      ),
      ElevatedButton(
        onPressed: () {
          final secret = _secretController.text.trim();
          if (secret.isNotEmpty) Navigator.pop(context, secret);
        },
        child: const Text('متابعة'),
      ),
    ],
  );
}

class _BrandHeader extends StatelessWidget {
  const _BrandHeader();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
      decoration: const BoxDecoration(
        color: AppColors.brand,
        borderRadius: BorderRadius.only(
          bottomLeft: Radius.circular(56),
          bottomRight: Radius.circular(56),
        ),
      ),
      child: Column(
        children: [
          Image.asset(
            'assets/branding/smart_event_logo.png',
            width: 86,
            height: 86,
            semanticLabel: 'شعار نظام إدارة الفعاليات الذكي',
          ),
          const SizedBox(height: 14),
          const Text(
            'نظام إدارة الفعاليات الذكي',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 24,
              height: 1.25,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          const FittedBox(
            fit: BoxFit.scaleDown,
            child: Directionality(
              textDirection: TextDirection.ltr,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _BrandLine(),
                  SizedBox(width: 16),
                  Text(
                    'Smart Event Platform',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w400,
                      fontFamily: 'Roboto',
                    ),
                  ),
                  SizedBox(width: 16),
                  _BrandLine(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BrandLine extends StatelessWidget {
  const _BrandLine();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 42,
      height: 3,
      decoration: BoxDecoration(
        color: AppColors.accent,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}

class _LoginCard extends StatelessWidget {
  const _LoginCard({
    required this.formKey,
    required this.emailController,
    required this.passwordController,
    required this.loading,
    required this.showPassword,
    required this.errorMessage,
    required this.onTogglePassword,
    required this.onResetPassword,
    required this.onSubmit,
    required this.onGuest,
    required this.onBootstrapAdmin,
    required this.onRegister,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController emailController;
  final TextEditingController passwordController;
  final bool loading;
  final bool showPassword;
  final String? errorMessage;
  final VoidCallback onTogglePassword;
  final VoidCallback onResetPassword;
  final VoidCallback onSubmit;
  final VoidCallback onGuest;
  final VoidCallback? onBootstrapAdmin;
  final VoidCallback onRegister;

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 3,
      shadowColor: Colors.black.withValues(alpha: 0.10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
        child: Form(
          key: formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _FieldLabel(label: 'البريد الإلكتروني'),
              const SizedBox(height: 8),
              TextFormField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.right,
                autofillHints: const [
                  AutofillHints.username,
                  AutofillHints.email,
                ],
                decoration: const InputDecoration(
                  hintText: 'أدخل بريدك الإلكتروني',
                  suffixIcon: Icon(Icons.email_outlined),
                ),
                validator: InputValidators.email,
              ),
              const SizedBox(height: 22),
              const _FieldLabel(label: 'كلمة المرور'),
              const SizedBox(height: 8),
              TextFormField(
                controller: passwordController,
                obscureText: !showPassword,
                textInputAction: TextInputAction.done,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.right,
                autofillHints: const [AutofillHints.password],
                onFieldSubmitted: (_) => loading ? null : onSubmit(),
                decoration: InputDecoration(
                  hintText: 'كلمة المرور',
                  suffixIcon: const Icon(Icons.lock_outline),
                  prefixIcon: IconButton(
                    tooltip: showPassword
                        ? 'إخفاء كلمة المرور'
                        : 'إظهار كلمة المرور',
                    onPressed: loading ? null : onTogglePassword,
                    icon: Icon(
                      showPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                  ),
                ),
                validator: InputValidators.password,
              ),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                  onPressed: loading ? null : onResetPassword,
                  child: const Text('نسيت كلمة المرور؟'),
                ),
              ),
              if (errorMessage != null) ...[
                const SizedBox(height: 2),
                Semantics(
                  liveRegion: true,
                  child: Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.danger.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      errorMessage!,
                      textAlign: TextAlign.right,
                      style: const TextStyle(color: AppColors.danger),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                height: 54,
                child: ElevatedButton(
                  onPressed: loading ? null : onSubmit,
                  child: loading
                      ? const SizedBox.square(
                          dimension: 21,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          'تسجيل الدخول',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 18),
              const _GuestDivider(),
              const SizedBox(height: 16),
              SizedBox(
                height: 52,
                child: OutlinedButton.icon(
                  onPressed: loading ? null : onGuest,
                  icon: const Icon(Icons.person_outline),
                  label: const Text(
                    'دخول كضيف',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.brand,
                    side: const BorderSide(color: AppColors.brand, width: 1.5),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              if (onBootstrapAdmin != null) ...[
                TextButton(
                  onPressed: loading ? null : onBootstrapAdmin,
                  child: const Text(
                    'إعداد المدير الأول',
                    style: TextStyle(
                      color: AppColors.danger,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
              ],
              TextButton(
                onPressed: loading ? null : onRegister,
                child: const Text(
                  'إنشاء حساب جديد',
                  style: TextStyle(
                    color: AppColors.accent,
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                CloudFeatureFlags.syncEnabled
                    ? 'الحسابات والفعاليات تعمل أولاً على هذا الجهاز وتُزامن مع Firebase عند وجود اتصال وحساب سحابي.'
                    : 'الحسابات والفعاليات محفوظة محلياً على هذا الجهاز فقط.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: 11),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      textAlign: TextAlign.right,
      style: const TextStyle(
        color: AppColors.brand,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

class _GuestDivider extends StatelessWidget {
  const _GuestDivider();

  @override
  Widget build(BuildContext context) {
    return const Row(
      children: [
        Expanded(child: Divider(color: Color(0xFFD0D5DD))),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: 14),
          child: Text(
            'أو',
            style: TextStyle(color: AppColors.muted, fontSize: 16),
          ),
        ),
        Expanded(child: Divider(color: Color(0xFFD0D5DD))),
      ],
    );
  }
}
