import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_theme.dart';
import '../../lib/features/design/presentation/pages/live_design_pages.dart';
import '../helpers/load_app_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets('screen 02 reference is the production splash page', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      MaterialApp(
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        supportedLocales: const [Locale('ar')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        theme: AppTheme.light(),
        home: const SplashPage(),
      ),
    );
    // SplashPage has an indeterminate progress animation; do not pumpAndSettle.
    await tester.pump(const Duration(milliseconds: 16));

    expect(find.byType(SplashPage), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
    expect(find.text('نظام إدارة الفعاليات الذكي'), findsOneWidget);
    expect(find.text('Smart Event Platform'), findsOneWidget);
    expect(find.text('البيانات المحلية متاحة دون اتصال'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    await expectLater(
      find.byType(SplashPage),
      matchesGoldenFile('../goldens/visual_screen_02.png'),
    );
  });
}
