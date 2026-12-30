import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/app_models.dart';
import '../../../lib/app/app_providers.dart';
import '../../../lib/app/app_theme.dart';
import '../../../lib/core/cloud/cloud_feature_flags.dart';
import '../../../lib/features/auth/domain/entities/user.dart';
import '../../../lib/features/auth/presentation/pages/login_page.dart';
import '../../helpers/load_app_fonts.dart';

class _WrongRoleAuthController extends AuthController {
  bool signedOut = false;

  @override
  Future<User?> build() async => null;

  @override
  Future<User> signIn({
    required String email,
    required String password,
  }) async => User(
    id: 'participant-test',
    name: 'مشارك',
    email: email,
    role: 'participant',
    createdAt: DateTime.utc(2026, 12, 30),
  );

  @override
  Future<void> signOut() async {
    signedOut = true;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(loadAppFonts);

  testWidgets('bootstrap secret prompt is skipped only for emulator builds', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(390, 844)
      ..devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('ar'),
          home: const LoginPage(role: AppRole.admin),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('إعداد المدير الأول'));
    await tester.pumpAndSettle();

    expect(
      find.text('رمز التهيئة السري'),
      CloudFeatureFlags.useFirebaseEmulators ? findsNothing : findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin login rejects an account with another role', (
    tester,
  ) async {
    final authController = _WrongRoleAuthController();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [authControllerProvider.overrideWith(() => authController)],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('ar'),
          home: const LoginPage(role: AppRole.admin),
        ),
      ),
    );

    await tester.enterText(
      find.byType(TextFormField).at(0),
      'participant@example.test',
    );
    await tester.enterText(find.byType(TextFormField).at(1), 'SecurePass!2026');
    final signInButton = find.text('تسجيل الدخول');
    await tester.ensureVisible(signInButton);
    await tester.pumpAndSettle();
    await tester.tap(signInButton);
    await tester.pumpAndSettle();

    expect(authController.signedOut, isTrue);
    expect(
      find.text(
        'هذا الحساب لا يطابق نوع الدخول المحدد. اختر نوع الدخول المطابق للحساب.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
