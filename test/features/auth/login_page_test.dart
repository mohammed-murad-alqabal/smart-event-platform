import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/app_theme.dart';
import '../../../lib/core/cloud/cloud_feature_flags.dart';
import '../../../lib/features/auth/presentation/pages/login_page.dart';
import '../../helpers/load_app_fonts.dart';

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
          home: const LoginPage(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('إعداد المدير الأول'));
    await tester.pumpAndSettle();

    expect(
      find.text('رمز التهيئة السري'),
      CloudFeatureFlags.useFirebaseEmulators
          ? findsNothing
          : findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });
}
