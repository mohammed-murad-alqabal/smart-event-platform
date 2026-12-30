import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/app_providers.dart';
import '../../../lib/app/app_theme.dart';
import '../../../lib/app/router/app_routes.dart';
import '../../../lib/features/auth/domain/entities/user.dart';
import '../../../lib/features/auth/presentation/pages/login_page.dart';
import '../../../lib/features/auth/presentation/pages/role_selection_page.dart';

class _GuestAuthController extends AuthController {
  bool guestSignInRequested = false;

  @override
  Future<User?> build() async => null;

  @override
  Future<User> signInAsGuest() async {
    guestSignInRequested = true;
    return User(
      id: 'guest-test',
      name: 'زائر',
      email: 'guest-test@local.invalid',
      role: 'participant',
      createdAt: DateTime.utc(2026, 12, 30),
    );
  }
}

void main() {
  testWidgets('shows distinct login choices for guest and account roles', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light(), home: const RoleSelectionPage()),
    );

    expect(find.text('الدخول كزائر'), findsOneWidget);
    expect(find.text('دخول المشارك'), findsOneWidget);
    expect(find.text('دخول المنظم'), findsOneWidget);
    expect(find.text('دخول المدير'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('opens the organizer-specific login page', (tester) async {
    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light(), home: const RoleSelectionPage()),
    );

    await tester.tap(find.byKey(const ValueKey('role-choice-organizer')));
    await tester.pumpAndSettle();

    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.text('دخول المنظم'), findsOneWidget);
    expect(find.text('دخول كضيف'), findsNothing);
    expect(find.text('إنشاء حساب مشارك'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'guest choice starts a guest session and opens participant home',
    (tester) async {
      final authController = _GuestAuthController();
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authControllerProvider.overrideWith(() => authController),
          ],
          child: MaterialApp(
            theme: AppTheme.light(),
            initialRoute: '/entry',
            onGenerateRoute: (settings) {
              if (settings.name == '/entry') {
                return MaterialPageRoute<void>(
                  builder: (_) => const RoleSelectionPage(),
                );
              }
              if (settings.name == AppRoutes.home) {
                return MaterialPageRoute<void>(
                  builder: (_) => const Scaffold(body: Text('صفحة المشارك')),
                );
              }
              return null;
            },
          ),
        ),
      );

      await tester.tap(find.byKey(const ValueKey('role-choice-guest')));
      await tester.pumpAndSettle();

      expect(authController.guestSignInRequested, isTrue);
      expect(find.text('صفحة المشارك'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
