import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../lib/app/app_providers.dart';
import '../../lib/app/app_theme.dart';
import '../../lib/features/auth/domain/entities/user.dart';
import '../../lib/features/events/domain/entities/event.dart';
import '../../lib/features/design/presentation/pages/live_design_pages.dart';
import '../helpers/load_app_fonts.dart';

final _offlineFixtureUser = User(
  id: 'guest-screen-22-fixture',
  name: 'مستخدم fixture',
  email: 'screen-22-fixture@example.test',
  role: 'participant',
  createdAt: DateTime.utc(2026, 1, 1),
);

Widget _screen22Fixture() {
  return ProviderScope(
    overrides: [
      currentUserProvider.overrideWith((ref) async => _offlineFixtureUser),
      eventsProvider.overrideWith((ref) async => const <Event>[]),
    ],
    child: MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: OfflineStatusPage(),
      ),
    ),
  );
}

void _useReferenceViewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets('screen 22 offline status renders the production page', (
    tester,
  ) async {
    _useReferenceViewport(tester);
    await tester.pumpWidget(_screen22Fixture());
    await tester.pumpAndSettle();

    expect(find.byType(OfflineStatusPage), findsOneWidget);
    expect(find.text('حالة البيانات المحلية'), findsOneWidget);
    expect(find.textContaining('تعمل الميزات محلياً'), findsOneWidget);
    expect(
      find.textContaining('SQLite هي مصدر التشغيل المحلي'),
      findsOneWidget,
    );
    expect(find.text('الفعاليات المتاحة لهذا الحساب'), findsOneWidget);
    expect(find.text('0'), findsOneWidget);

    await expectLater(
      find.byType(OfflineStatusPage),
      matchesGoldenFile('../goldens/visual_screen_22.png'),
    );
  });
}
