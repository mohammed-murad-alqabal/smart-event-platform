import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/features/auth/domain/entities/user.dart';
import '../../lib/features/contacts/presentation/pages/business_card_ocr_page.dart';
import '../helpers/load_app_fonts.dart';

/// Explicit local fixture: no physical camera, permissions, or device OCR are used.
final _fixtureUser = User(
  id: 'fixture-screen-11-user',
  name: 'مستخدم اختبار شاشة 11',
  email: 'screen11@example.test',
  role: 'participant',
  createdAt: DateTime.utc(2026, 1, 1),
);

Widget _fixturePage() => ProviderScope(
  overrides: [currentUserProvider.overrideWith((ref) async => _fixtureUser)],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: const Directionality(
      textDirection: TextDirection.rtl,
      child: BusinessCardOcrPage(),
    ),
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets(
    'screen 11 golden renders the production OCR page with explicit local fixture',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(_fixturePage());
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpAndSettle();

      expect(find.byType(BusinessCardOcrPage), findsOneWidget);
      expect(find.text('التقاط صورة البطاقة'), findsOneWidget);
      expect(find.text('إدخال البيانات يدوياً'), findsOneWidget);
      expect(find.text('كاميرا فعلية'), findsNothing);

      await expectLater(
        find.byType(BusinessCardOcrPage),
        matchesGoldenFile('../goldens/visual_screen_11.png'),
      );
    },
  );
}
