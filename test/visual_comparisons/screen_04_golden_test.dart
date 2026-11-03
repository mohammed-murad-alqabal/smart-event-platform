import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/features/auth/domain/entities/user.dart';
import '../../lib/features/design/presentation/pages/live_design_pages.dart';
import '../helpers/load_app_fonts.dart';

/// Explicit local fixture for the production ProfilePage golden.
/// This is a data fixture, not a device/camera/permission simulation.
final _profileFixture = User(
  id: 'profile-golden-fixture',
  name: 'محمد مراد',
  email: 'participant@example.test',
  phone: '+967 777 000 000',
  role: 'participant',
  createdAt: DateTime.utc(2026, 1, 15),
);

class _FixtureAuthController extends AuthController {
  @override
  Future<User?> build() async => _profileFixture;

  @override
  Future<void> signOut() async {}
}

Widget _productionProfilePage() => ProviderScope(
  overrides: [
    currentUserProvider.overrideWith((ref) async => _profileFixture),
    authControllerProvider.overrideWith(() => _FixtureAuthController()),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const Directionality(
      textDirection: TextDirection.rtl,
      child: ProfilePage(),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets('screen 04 Profile production page golden', (tester) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_productionProfilePage());
    await tester.pumpAndSettle();

    expect(find.text('محمد مراد'), findsOneWidget);
    expect(find.text('participant@example.test'), findsOneWidget);
    await expectLater(
      find.byType(ProfilePage),
      matchesGoldenFile('../../test/goldens/visual_screen_04.png'),
    );
  });
}
