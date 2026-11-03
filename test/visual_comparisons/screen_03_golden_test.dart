import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_theme.dart';
import '../../lib/features/design/presentation/pages/live_design_pages.dart';
import '../helpers/load_app_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets(
    'screen 03 registration empty state matches the production page',
    (tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            locale: const Locale('ar'),
            supportedLocales: const [Locale('ar'), Locale('en')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: const RegistrationPage(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byType(RegistrationPage), findsOneWidget);
      expect(find.text('إنشاء حساب جديد'), findsOneWidget);

      await expectLater(
        find.byType(RegistrationPage),
        matchesGoldenFile('../goldens/visual_screen_03.png'),
      );
    },
  );
}
