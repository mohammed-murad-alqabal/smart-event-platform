import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import '../../../../core/utils/input_validators.dart';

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
    final validationMessage = InputValidators.email(email);
    if (validationMessage != null) {
      setState(() => errorMessage = validationMessage);
      return;
    }
    setState(() {
      loading = true;
      errorMessage = null;
    });
    try {
      await ref
          .read(authControllerProvider.notifier)
          .sendPasswordResetEmail(email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('إذا كان البريد مسجلاً فستصلك تعليمات إعادة التعيين.'),
        ),
      );
    } catch (error) {
      if (mounted) setState(() => errorMessage = _message(error));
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
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: AppColors.brand,
                      borderRadius: BorderRadius.circular(28),
                    ),
                    child: Column(
                      children: [
                        Image.asset(
                          'assets/branding/smart_event_logo.png',
                          width: 76,
                          height: 76,
                          semanticLabel: 'شعار منصة إدارة الفعاليات',
                        ),
                        const SizedBox(height: 12),
                        const Text(
                          'منصة إدارة الفعاليات',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 6),
                        const Text(
                          'تسجيل آمن عبر Firebase',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70, fontSize: 15),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 28),
                  Text(
                    'تسجيل الدخول',
                    style: Theme.of(context).textTheme.headlineSmall
                        ?.copyWith(fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  const Text('أدخل بيانات حسابك في منصة إدارة الفعاليات.'),
                  const SizedBox(height: 22),
                  TextFormField(
                    controller: emailController,
                    keyboardType: TextInputType.emailAddress,
                    textInputAction: TextInputAction.next,
                    autofillHints: const [
                      AutofillHints.username,
                      AutofillHints.email,
                    ],
                    decoration: const InputDecoration(
                      labelText: 'البريد الإلكتروني',
                      prefixIcon: Icon(Icons.email_outlined),
                    ),
                    validator: InputValidators.email,
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: passwordController,
                    obscureText: !showPassword,
                    textInputAction: TextInputAction.done,
                    autofillHints: const [AutofillHints.password],
                    onFieldSubmitted: (_) => loading ? null : _continue(),
                    decoration: InputDecoration(
                      labelText: 'كلمة المرور',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        tooltip: showPassword
                            ? 'إخفاء كلمة المرور'
                            : 'إظهار كلمة المرور',
                        onPressed: () =>
                            setState(() => showPassword = !showPassword),
                        icon: Icon(
                          showPassword
                              ? Icons.visibility_off
                              : Icons.visibility,
                        ),
                      ),
                    ),
                    validator: InputValidators.password,
                  ),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TextButton(
                      onPressed: loading ? null : _resetPassword,
                      child: const Text('نسيت كلمة المرور؟'),
                    ),
                  ),
                  if (errorMessage != null) ...[
                    const SizedBox(height: 14),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        errorMessage!,
                        style: const TextStyle(color: AppColors.danger),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  ElevatedButton.icon(
                    onPressed: loading ? null : _continue,
                    icon: loading
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.login),
                    label: Text(loading ? 'جارٍ التحقق...' : 'تسجيل الدخول'),
                  ),
                  const SizedBox(height: 10),
                  OutlinedButton.icon(
                    onPressed: loading ? null : _continueAsGuest,
                    icon: const Icon(Icons.person_outline),
                    label: const Text('المتابعة كزائر'),
                  ),
                  const SizedBox(height: 4),
                  TextButton(
                    onPressed: loading
                        ? null
                        : () =>
                              Navigator.pushNamed(context, AppRoutes.register),
                    child: const Text('إنشاء حساب جديد'),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'تتم إدارة الحسابات عبر Firebase. بيانات الفعاليات تبقى محلية على هذا الجهاز حالياً.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
