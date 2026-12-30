import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../app/app_models.dart';
import '../../../../app/app_providers.dart';
import '../../../../app/app_theme.dart';
import '../../../../app/router/app_routes.dart';
import 'login_page.dart';

class RoleSelectionPage extends ConsumerStatefulWidget {
  const RoleSelectionPage({super.key});

  @override
  ConsumerState<RoleSelectionPage> createState() => _RoleSelectionPageState();
}

class _RoleSelectionPageState extends ConsumerState<RoleSelectionPage> {
  bool _loading = false;
  String? _errorMessage;

  void _openLogin(AppRole role) {
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => LoginPage(role: role)));
  }

  Future<void> _continueAsGuest() async {
    setState(() {
      _loading = true;
      _errorMessage = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).signInAsGuest();
      if (!mounted) return;
      Navigator.of(context)
          .pushNamedAndRemoveUntil(AppRoutes.home, (_) => false);
    } catch (error) {
      if (mounted) {
        setState(
          () =>
              _errorMessage = error.toString().replaceFirst('Bad state: ', ''),
        );
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.surface,
    body: SafeArea(
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Icon(
                    Icons.event_available_rounded,
                    color: AppColors.brand,
                    size: 52,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'مرحباً بك في منصة الفعاليات',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      color: AppColors.brand,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'اختر نوع الدخول للمتابعة إلى الواجهة المناسبة.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.muted, height: 1.5),
                  ),
                  const SizedBox(height: 24),
                  _RoleOption(
                    key: const ValueKey('role-choice-guest'),
                    title: 'الدخول كزائر',
                    description: 'تصفح الفعاليات دون إنشاء حساب.',
                    icon: Icons.person_outline_rounded,
                    loading: _loading,
                    onPressed: _loading ? null : _continueAsGuest,
                  ),
                  _RoleOption(
                    key: const ValueKey('role-choice-participant'),
                    title: 'دخول المشارك',
                    description: 'التذاكر والجلسات والفعاليات المحفوظة.',
                    icon: Icons.confirmation_number_outlined,
                    onPressed: _loading
                        ? null
                        : () => _openLogin(AppRole.participant),
                  ),
                  _RoleOption(
                    key: const ValueKey('role-choice-organizer'),
                    title: 'دخول المنظم',
                    description: 'إدارة الفعاليات والجلسات والحضور.',
                    icon: Icons.event_note_outlined,
                    onPressed: _loading
                        ? null
                        : () => _openLogin(AppRole.organizer),
                  ),
                  _RoleOption(
                    key: const ValueKey('role-choice-admin'),
                    title: 'دخول المدير',
                    description: 'إدارة المستخدمين والصلاحيات وإعدادات النظام.',
                    icon: Icons.admin_panel_settings_outlined,
                    onPressed: _loading
                        ? null
                        : () => _openLogin(AppRole.admin),
                  ),
                  if (_errorMessage != null) ...[
                    const SizedBox(height: 8),
                    Semantics(
                      liveRegion: true,
                      child: Text(
                        _errorMessage!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppColors.danger),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  const Text(
                    'حسابات المنظمين والمديرين تُمنح صلاحياتها من إدارة المستخدمين.',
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

class _RoleOption extends StatelessWidget {
  const _RoleOption({
    required this.title,
    required this.description,
    required this.icon,
    required this.onPressed,
    this.loading = false,
    super.key,
  });

  final String title;
  final String description;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) => Card(
    margin: const EdgeInsets.only(bottom: 10),
    color: AppColors.surfaceVariant,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
    child: InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(16),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.brand.withValues(alpha: .08),
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(icon, color: AppColors.brand),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: AppColors.brand,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    description,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 12,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 10),
            if (loading)
              const SizedBox.square(
                dimension: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            else
              const Icon(Icons.arrow_forward_ios_rounded, size: 16),
          ],
        ),
      ),
    ),
  );
}
