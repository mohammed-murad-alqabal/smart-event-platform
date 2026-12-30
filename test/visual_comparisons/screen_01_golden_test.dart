import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_models.dart';
import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/features/auth/domain/entities/user.dart';
import '../../lib/features/auth/presentation/pages/login_page.dart';
import '../helpers/load_app_fonts.dart';

class _FixtureAuthController extends AuthController {
  @override
  Future<User?> build() async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets('screen 01 reference is the production login page', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authControllerProvider.overrideWith(_FixtureAuthController.new),
        ],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: AppTheme.light(),
          home: const LoginPage(role: AppRole.participant),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('نظام إدارة الفعاليات الذكي'), findsOneWidget);
    expect(find.text('Smart Event Platform'), findsOneWidget);
    expect(find.text('تسجيل الدخول'), findsOneWidget);
    expect(find.text('دخول المشارك'), findsOneWidget);
    expect(find.text('دخول كضيف'), findsNothing);

    await expectLater(
      find.byType(LoginPage),
      matchesGoldenFile('../goldens/visual_screen_01.png'),
    );
  });
}
