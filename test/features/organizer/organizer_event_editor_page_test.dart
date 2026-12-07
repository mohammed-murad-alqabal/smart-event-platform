import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../lib/app/app_providers.dart';
import '../../../lib/app/app_theme.dart';
import '../../../lib/features/auth/domain/entities/user.dart';
import '../../../lib/features/events/domain/entities/event.dart';
import '../../../lib/features/organizer/presentation/pages/organizer_event_editor_page.dart';
import '../../helpers/load_app_fonts.dart';

final _organizer = User(
  id: 'organizer-widget-test',
  name: 'منظم الاختبار',
  email: 'organizer-widget@example.test',
  role: 'organizer',
  createdAt: DateTime.utc(2026, 1, 1),
);

class _FakeOrganizerEventController extends OrganizerEventController {
  _FakeOrganizerEventController({this.failure});

  final Object? failure;
  Event? savedEvent;
  bool? wasUpdate;

  @override
  Future<void> build() async {}

  @override
  Future<void> save(Event event, {required bool update}) async {
    savedEvent = event;
    wasUpdate = update;
    state = const AsyncLoading();
    await Future<void>.delayed(Duration.zero);
    if (failure != null) {
      state = AsyncError(failure!, StackTrace.current);
      return;
    }
    state = const AsyncData(null);
  }
}

Event _initialEvent({String status = 'draft'}) => Event(
  id: 'event-widget-test',
  organizerId: _organizer.id,
  title: 'فعالية واجهة الاختبار',
  description: 'وصف ثابت للـgolden',
  startsAt: DateTime.utc(2026, 5, 1, 9),
  endsAt: DateTime.utc(2026, 5, 1, 17),
  registrationClosesAt: DateTime.utc(2026, 4, 30, 23),
  location: 'قاعة الاختبار',
  capacity: 120,
  status: status,
  createdAt: DateTime.utc(2026, 1, 1),
);

Widget _page({
  required _FakeOrganizerEventController controller,
  Event? initial,
}) => ProviderScope(
  overrides: [
    currentUserProvider.overrideWith((ref) async => _organizer),
    organizerEventControllerProvider.overrideWith(() => controller),
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    home: OrganizerEventEditorPage(initial: initial),
  ),
);

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> _enterVisibleText(
  WidgetTester tester,
  Finder finder,
  String text,
) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.enterText(finder, text);
}

Future<void> _triggerSaveDraft(WidgetTester tester) async {
  final finder = find.ancestor(
    of: find.text('حفظ كمسودة'),
    matching: find.byType(OutlinedButton),
  );
  tester.widget<OutlinedButton>(finder).onPressed!.call();
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadAppFonts);

  testWidgets('يتحقق من النموذج قبل الحفظ ولا يستدعي controller', (
    tester,
  ) async {
    final controller = _FakeOrganizerEventController();
    await tester.pumpWidget(_page(controller: controller));
    await tester.pumpAndSettle();

    await _tapVisible(tester, find.text('إنشاء الفعالية'));

    expect(find.text('اسم الفعالية مطلوب.'), findsOneWidget);
    expect(find.text('الموقع مطلوب.'), findsOneWidget);
    expect(find.text('حدد تاريخ البداية.'), findsOneWidget);
    expect(find.text('حدد تاريخ النهاية.'), findsOneWidget);
    expect(controller.savedEvent, isNull);
  });

  testWidgets('يحفظ كمسودة عبر fake OrganizerEventController', (tester) async {
    final controller = _FakeOrganizerEventController();
    await tester.pumpWidget(
      _page(controller: controller, initial: _initialEvent()),
    );
    await tester.pumpAndSettle();

    await _tapVisible(tester, find.text('حفظ كمسودة'));

    expect(controller.savedEvent?.status, 'draft');
    expect(controller.wasUpdate, isTrue);
  });

  testWidgets('يحفظ ويفعّل عبر fake OrganizerEventController', (tester) async {
    final controller = _FakeOrganizerEventController();
    await tester.pumpWidget(
      _page(controller: controller, initial: _initialEvent()),
    );
    await tester.pumpAndSettle();

    await _tapVisible(tester, find.text('حفظ وتفعيل الفعالية'));

    expect(controller.savedEvent?.status, 'active');
    expect(controller.wasUpdate, isTrue);
  });

  testWidgets('يتيح إظهار الفعالية للمشاركين على الجهاز المحلي', (
    tester,
  ) async {
    final controller = _FakeOrganizerEventController();
    await tester.pumpWidget(_page(controller: controller));
    await tester.pumpAndSettle();

    expect(
      find.textContaining(
        'تظهر الفعالية للمشاركين المسجلين على هذا الجهاز فقط',
      ),
      findsOneWidget,
    );
    final localAvailabilitySwitch = find.ancestor(
      of: find.text('إتاحة للمشاركين على هذا الجهاز'),
      matching: find.byType(SwitchListTile),
    );
    expect(
      tester.widget<SwitchListTile>(localAvailabilitySwitch).onChanged,
      isNotNull,
    );
  });

  testWidgets('يعرض خطأ controller ولا يغلق الصفحة عند فشل الحفظ', (
    tester,
  ) async {
    final controller = _FakeOrganizerEventController(
      failure: StateError('تعذر الحفظ التجريبي.'),
    );
    await tester.pumpWidget(
      _page(controller: controller, initial: _initialEvent()),
    );
    await tester.pumpAndSettle();

    await _tapVisible(tester, find.text('حفظ كمسودة'));

    expect(find.text('تعذر الحفظ التجريبي.'), findsOneWidget);
    expect(find.text('تعديل الفعالية'), findsOneWidget);
    expect(
      find.textContaining('تُحفظ التغييرات على هذا الجهاز.'),
      findsOneWidget,
    );
  });

  testWidgets('يحذر من فقدان التغييرات عند التنقل ويتيح متابعة التحرير', (
    tester,
  ) async {
    final controller = _FakeOrganizerEventController();
    await tester.pumpWidget(
      _page(controller: controller, initial: _initialEvent()),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'عنوان معدل');
    await tester.tap(find.text('لوحة التحكم'));
    await tester.pumpAndSettle();

    expect(find.text('تجاهل التعديلات؟'), findsOneWidget);
    expect(
      find.text('ستفقد التغييرات غير المحفوظة في نموذج الفعالية.'),
      findsOneWidget,
    );
    await tester.tap(find.text('متابعة التحرير'));
    await tester.pumpAndSettle();

    expect(find.text('تعديل الفعالية'), findsOneWidget);
    expect(find.text('تجاهل التعديلات؟'), findsNothing);
  });

  testWidgets('يحفظ نوع الفعالية والقاعات ومفاتيح QR والتسجيل', (tester) async {
    final controller = _FakeOrganizerEventController();
    await tester.pumpWidget(
      _page(controller: controller, initial: _initialEvent()),
    );
    await tester.pumpAndSettle();

    final eventType = find.text('مؤتمر').first;
    await tester.ensureVisible(eventType);
    await tester.tap(eventType);
    await tester.pumpAndSettle();
    await tester.tap(find.text('ورشة عمل').last);
    await tester.pumpAndSettle();

    await _tapVisible(tester, find.byTooltip('زيادة عدد القاعات'));
    await _tapVisible(tester, find.text('تفعيل رموز QR'));
    await _tapVisible(tester, find.text('السماح بالتسجيل العام'));
    await _tapVisible(tester, find.text('حفظ كمسودة'));

    expect(controller.savedEvent?.eventType, 'workshop');
    expect(controller.savedEvent?.roomCount, 2);
    expect(controller.savedEvent?.qrEnabled, isFalse);
    expect(controller.savedEvent?.publicRegistrationEnabled, isFalse);
  });

  testWidgets('يحفظ metadata ويحافظ على GPS عند تعديل بيانات الفعالية', (
    tester,
  ) async {
    final controller = _FakeOrganizerEventController();
    final initial = _initialEvent().copyWith(
      latitude: 24.7136,
      longitude: 46.6753,
      organizingEntity: 'الجامعة',
      purpose: 'تعزيز البحث',
      objectives: const ['التعلم'],
      targetAudience: 'الباحثون',
      tracks: const ['الذكاء الاصطناعي'],
      country: 'السعودية',
      city: 'الرياض',
    );
    await tester.pumpWidget(_page(controller: controller, initial: initial));
    await tester.pumpAndSettle();

    await _enterVisibleText(
      tester,
      find.byKey(const ValueKey('event-organizing-entity')),
      'جامعة التقنية',
    );
    await _enterVisibleText(
      tester,
      find.byKey(const ValueKey('event-purpose')),
      'تعزيز الابتكار المحلي',
    );
    await _enterVisibleText(
      tester,
      find.byKey(const ValueKey('event-objectives')),
      'تعلم مهارات جديدة\nبناء شراكات',
    );
    await _enterVisibleText(
      tester,
      find.byKey(const ValueKey('event-target-audience')),
      'الطلاب والممارسون',
    );
    await _enterVisibleText(
      tester,
      find.byKey(const ValueKey('event-tracks')),
      'الذكاء الاصطناعي\nريادة الأعمال',
    );
    await _enterVisibleText(
      tester,
      find.byKey(const ValueKey('event-country')),
      'اليمن',
    );
    await _enterVisibleText(
      tester,
      find.byKey(const ValueKey('event-city')),
      'صنعاء',
    );
    await _enterVisibleText(
      tester,
      find.byKey(const ValueKey('event-address')),
      'جامعة صنعاء، القاعة الكبرى',
    );
    await _triggerSaveDraft(tester);

    final saved = controller.savedEvent!;
    expect(saved.organizingEntity, 'جامعة التقنية');
    expect(saved.purpose, 'تعزيز الابتكار المحلي');
    expect(saved.objectives, ['تعلم مهارات جديدة', 'بناء شراكات']);
    expect(saved.targetAudience, 'الطلاب والممارسون');
    expect(saved.tracks, ['الذكاء الاصطناعي', 'ريادة الأعمال']);
    expect(saved.country, 'اليمن');
    expect(saved.city, 'صنعاء');
    expect(saved.location, 'جامعة صنعاء، القاعة الكبرى');
    expect(saved.latitude, 24.7136);
    expect(saved.longitude, 46.6753);
  });

  testWidgets('يرفض حفظ إحداثي منفرد ويطلب إحداثيي GPS معاً', (tester) async {
    final controller = _FakeOrganizerEventController();
    await tester.pumpWidget(
      _page(controller: controller, initial: _initialEvent()),
    );
    await tester.pumpAndSettle();

    await _enterVisibleText(
      tester,
      find.byKey(const ValueKey('event-latitude')),
      '٢٤٫٧١٣٦',
    );
    await _triggerSaveDraft(tester);

    expect(
      find.text('أدخل خط العرض وخط الطول معاً أو اتركهما فارغين.'),
      findsOneWidget,
    );
    expect(controller.savedEvent, isNull);
  });

  testWidgets('يطبّع الأرقام العربية في إحداثيات GPS إلى قيم عددية', (
    tester,
  ) async {
    final controller = _FakeOrganizerEventController();
    await tester.pumpWidget(
      _page(controller: controller, initial: _initialEvent()),
    );
    await tester.pumpAndSettle();

    await _enterVisibleText(
      tester,
      find.byKey(const ValueKey('event-latitude')),
      '٢٤٫٧١٣٦',
    );
    await _enterVisibleText(
      tester,
      find.byKey(const ValueKey('event-longitude')),
      '٤٦٫٦٧٥٣',
    );
    await _triggerSaveDraft(tester);

    expect(controller.savedEvent?.latitude, 24.7136);
    expect(controller.savedEvent?.longitude, 46.6753);
  });

  testWidgets('screen 14 golden uses the fixed Flutter widget renderer', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final controller = _FakeOrganizerEventController();
    await tester.pumpWidget(_page(controller: controller));
    await tester.pumpAndSettle();

    await expectLater(
      find.byType(OrganizerEventEditorPage),
      matchesGoldenFile('../../goldens/screen_14_create_event.png'),
    );
  });
}
