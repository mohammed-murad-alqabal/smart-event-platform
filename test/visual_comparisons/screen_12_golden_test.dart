import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:smart_event_platform/app/app_providers.dart';
import 'package:smart_event_platform/app/app_theme.dart';
import 'package:smart_event_platform/features/contacts/data/models/business_contact_model.dart';
import 'package:smart_event_platform/features/design/presentation/pages/live_design_pages.dart';

import '../helpers/load_app_fonts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(loadAppFonts);

  testWidgets('screen 12 contacts networking uses production ContactsPage', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final fixtureContacts = <BusinessContactModel>[
      _contact('contact-1', 'د. أحمد علي', 'جامعة صنعاء', 'ahmed@example.test'),
      _contact('contact-2', 'سارة محمد', 'مؤسسة الابتكار', 'sara@example.test'),
      _contact('contact-3', 'خالد حسن', 'شركة التقنية', 'khaled@example.test'),
      _contact(
        'contact-4',
        'منى عبدالله',
        'مركز الفعاليات',
        'mona@example.test',
      ),
      _contact(
        'contact-5',
        'يوسف صالح',
        'شبكة رواد الأعمال',
        'yousef@example.test',
      ),
    ];

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          contactsProvider.overrideWith((ref) async => fixtureContacts),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: Locale('ar'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: ContactsPage(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('جهات الاتصال'), findsOneWidget);
    expect(find.text('د. أحمد علي'), findsOneWidget);
    expect(find.text('إضافة من بطاقة عمل'), findsOneWidget);
    expect(find.byTooltip('تعديل'), findsAtLeastNWidgets(4));
    await expectLater(
      find.byType(ContactsPage),
      matchesGoldenFile('../../test/goldens/visual_screen_12.png'),
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(find.text('يوسف صالح'), findsOneWidget);
  });

  testWidgets('contacts page does not overflow on a compact screen', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [contactsProvider.overrideWith((ref) async => [])],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('ar'),
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: SafeArea(
                child: Column(
                  children: [
                    const SizedBox(height: 52),
                    const Expanded(child: ContactsPage()),
                  ],
                ),
              ),
              bottomNavigationBar: const SizedBox(height: 64),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(find.text('لا توجد جهات اتصال'), findsOneWidget);
    await tester.ensureVisible(find.text('لا توجد جهات اتصال'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

BusinessContactModel _contact(
  String id,
  String name,
  String company,
  String email,
) {
  final timestamp = DateTime.utc(2026, 11, 3, 12, 0);
  return BusinessContactModel(
    id: id,
    ownerId: 'fixture-owner',
    name: name,
    company: company,
    email: email,
    phone: '+967 700 000 00$id',
    source: 'fixture',
    consentedAt: timestamp,
    createdAt: timestamp,
    updatedAt: timestamp,
  );
}
