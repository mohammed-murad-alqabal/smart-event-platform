import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../lib/app/app_providers.dart';
import '../../../lib/app/app_theme.dart';
import '../../../lib/features/attendance/data/services/qr_attendance_service.dart';
import '../../../lib/features/attendance/presentation/pages/qr_scanner_page.dart';
import '../../../lib/features/auth/domain/entities/user.dart';
import '../../../lib/features/organizer/domain/organizer_report_service.dart';
import '../../helpers/load_app_fonts.dart';

final _organizer = User(
  id: 'organizer-qr-widget-test',
  name: 'منظم QR الاختبار',
  email: 'organizer-qr@example.test',
  role: 'organizer',
  createdAt: DateTime.utc(2026, 1, 1),
);

class _FakeCamera extends StatefulWidget {
  const _FakeCamera({required this.onDetect, this.payload});

  final ValueChanged<BarcodeCapture> onDetect;
  final String? payload;

  @override
  State<_FakeCamera> createState() => _FakeCameraState();
}

class _FakeCameraState extends State<_FakeCamera> {
  late String? payload = widget.payload;

  void _sendPayload() {
    final value = payload;
    if (value == null) return;
    setState(() => payload = null);
    widget.onDetect(BarcodeCapture(barcodes: [Barcode(rawValue: value)]));
  }

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFF18383B),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.videocam_outlined, color: Colors.white, size: 54),
          const SizedBox(height: 12),
          const Text(
            'كاميرا اختبارية بدون جهاز فعلي',
            style: TextStyle(color: Colors.white),
          ),
          if (payload != null) ...[
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _sendPayload,
              child: const Text('إرسال payload'),
            ),
          ],
        ],
      ),
    ),
  );
}

class _FakeCheckIn {
  int previewCalls = 0;
  int calls = 0;
  int attendanceWrites = 0;
  bool failOnCheckIn = false;

  Future<QrCheckInPreview> preview({
    required String rawValue,
    required String sessionId,
    required User actor,
  }) async {
    previewCalls++;
    final payload = TicketQrPayload.parse(rawValue);
    if (payload == null) {
      throw const QrAttendanceFailure('رمز QR غير صالح.');
    }
    return const QrCheckInPreview(
      userName: 'مستخدم اختبار',
      eventId: 'event-qr-widget',
      eventTitle: 'فعالية اختبارية',
      sessionTitle: 'جلسة QR الاختبارية',
      ticketId: 'ticket-qr-widget',
    );
  }

  Future<QrCheckInResult> call({
    required String rawValue,
    required String sessionId,
    required User actor,
  }) async {
    calls++;
    final payload = TicketQrPayload.parse(rawValue);
    if (payload == null) {
      throw const QrAttendanceFailure('رمز QR غير صالح.');
    }
    if (failOnCheckIn) {
      throw const QrAttendanceFailure(
        'تغيرت صلاحية التذكرة؛ أعد مسحها قبل التسجيل.',
      );
    }

    attendanceWrites++;
    return QrCheckInResult(
      userName: 'مستخدم اختبار',
      eventId: 'event-qr-widget',
      eventTitle: 'فعالية اختبارية',
      sessionTitle: 'جلسة QR الاختبارية',
      ticketId: 'ticket-qr-widget',
      checkedInAt: DateTime.utc(2026, 5, 1, 10),
    );
  }
}

/// Allows the single rasterization pixel observed on the QR goldens between
/// local ARM64 and GitHub's x64 runner, while rejecting a two-pixel difference.
class _SinglePixelToleranceComparator extends LocalFileComparator {
  _SinglePixelToleranceComparator(super.testFile);

  static const _precisionTolerance = 0.0000031;

  @override
  Future<bool> compare(Uint8List imageBytes, Uri golden) async {
    final result = await GoldenFileComparator.compareLists(
      imageBytes,
      await getGoldenBytes(golden),
    );
    if (result.passed || result.diffPercent <= _precisionTolerance) {
      result.dispose();
      return true;
    }

    final error = await generateFailureOutput(result, golden, basedir);
    result.dispose();
    throw FlutterError(error);
  }
}

Widget _page({
  required String? payload,
  required _FakeCheckIn checkIn,
  List<Override> overrides = const [],
}) => ProviderScope(
  overrides: [
    currentUserProvider.overrideWith((ref) async => _organizer),
    ...overrides,
  ],
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: AppTheme.light(),
    locale: const Locale('ar'),
    supportedLocales: const [Locale('ar')],
    localizationsDelegates: GlobalMaterialLocalizations.delegates,
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: QrScannerPage(
        sessionId: 'session-qr-widget',
        cameraBuilder: (context, onDetect) =>
            _FakeCamera(onDetect: onDetect, payload: payload),
        previewHandler: checkIn.preview,
        checkInHandler: checkIn.call,
      ),
    ),
  ),
);

Future<void> _pumpFrames(WidgetTester tester) async {
  for (var frame = 0; frame < 6; frame++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void _useTallViewport(WidgetTester tester) {
  tester.view.devicePixelRatio = 1.0;
  tester.view.physicalSize = const Size(800, 1000);
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late GoldenFileComparator originalComparator;
  setUpAll(() async {
    originalComparator = goldenFileComparator;
    final testFile = (originalComparator as LocalFileComparator).basedir
        .resolve('qr_scanner_page_test.dart');
    goldenFileComparator = _SinglePixelToleranceComparator(testFile);
    await loadAppFonts();
  });
  tearDownAll(() => goldenFileComparator = originalComparator);

  testWidgets('يرفض payload غير صالح ويعرض رسالة الرفض دون كتابة حضور', (
    tester,
  ) async {
    _useTallViewport(tester);
    final checkIn = _FakeCheckIn();
    await tester.pumpWidget(_page(payload: 'not a valid qr', checkIn: checkIn));
    await _pumpFrames(tester);

    await tester.tap(find.text('إرسال payload'));
    await _pumpFrames(tester);

    expect(find.text('رمز QR غير صالح.'), findsOneWidget);
    expect(checkIn.previewCalls, 1);
    expect(checkIn.calls, 0);
    expect(checkIn.attendanceWrites, 0);
  });

  testWidgets('لا يسجل حضوراً حتى يؤكد المنظم المعاينة', (tester) async {
    _useTallViewport(tester);
    final checkIn = _FakeCheckIn();
    await tester.pumpWidget(
      _page(
        payload: 'smart-event://ticket?nonce=nonce-qr-widget-valid',
        checkIn: checkIn,
      ),
    );
    await _pumpFrames(tester);

    await tester.tap(find.text('إرسال payload'));
    await _pumpFrames(tester);

    expect(find.text('تأكيد تسجيل الحضور'), findsOneWidget);
    expect(find.text('مستخدم اختبار'), findsOneWidget);
    expect(find.text('فعالية اختبارية'), findsOneWidget);
    expect(find.text('جلسة QR الاختبارية'), findsOneWidget);
    expect(checkIn.previewCalls, 1);
    expect(checkIn.calls, 0);
    expect(checkIn.attendanceWrites, 0);

    await tester.tap(find.byKey(const Key('confirm-attendance')));
    await _pumpFrames(tester);

    expect(find.text('تم التحقق بنجاح'), findsOneWidget);
    expect(find.text('مستخدم اختبار'), findsOneWidget);
    expect(find.text('فعالية اختبارية'), findsOneWidget);
    expect(find.text('جلسة QR الاختبارية'), findsOneWidget);
    expect(checkIn.previewCalls, 1);
    expect(checkIn.calls, 1);
    expect(checkIn.attendanceWrites, 1);
  });

  testWidgets('إلغاء المعاينة لا يكتب الحضور ويتيح مسحاً جديداً', (
    tester,
  ) async {
    _useTallViewport(tester);
    final checkIn = _FakeCheckIn();
    await tester.pumpWidget(
      _page(
        payload: 'smart-event://ticket?nonce=nonce-qr-widget-valid',
        checkIn: checkIn,
      ),
    );
    await _pumpFrames(tester);
    await tester.tap(find.text('إرسال payload'));
    await _pumpFrames(tester);

    await tester.tap(find.byKey(const Key('cancel-attendance')));
    await _pumpFrames(tester);

    expect(find.text('أُلغي التسجيل؛ لم يُحفظ أي حضور.'), findsOneWidget);
    expect(find.text('مسح الرمز التالي'), findsOneWidget);
    expect(checkIn.calls, 0);
    expect(checkIn.attendanceWrites, 0);
  });

  testWidgets('يعيد التحقق بعد التأكيد ويرفض ticket تغيرت حالته', (
    tester,
  ) async {
    _useTallViewport(tester);
    final checkIn = _FakeCheckIn()..failOnCheckIn = true;
    await tester.pumpWidget(
      _page(
        payload: 'smart-event://ticket?nonce=nonce-qr-widget-valid',
        checkIn: checkIn,
      ),
    );
    await _pumpFrames(tester);
    await tester.tap(find.text('إرسال payload'));
    await _pumpFrames(tester);
    await tester.tap(find.byKey(const Key('confirm-attendance')));
    await _pumpFrames(tester);

    expect(
      find.text('تغيرت صلاحية التذكرة؛ أعد مسحها قبل التسجيل.'),
      findsOneWidget,
    );
    expect(find.text('تم التحقق بنجاح'), findsNothing);
    expect(checkIn.calls, 1);
    expect(checkIn.attendanceWrites, 0);
  });

  testWidgets('يبطل تقارير المنظم بعد نجاح check-in المؤكد', (tester) async {
    _useTallViewport(tester);
    final checkIn = _FakeCheckIn();
    var reportBuilds = 0;
    var summaryBuilds = 0;
    final reportProvider = organizerEventReportProvider(
      const OrganizerReportFilter(eventId: 'event-qr-widget'),
    );
    await tester.pumpWidget(
      _page(
        payload: 'smart-event://ticket?nonce=nonce-qr-widget-valid',
        checkIn: checkIn,
        overrides: [
          reportProvider.overrideWith((ref) async {
            reportBuilds++;
            return const OrganizerEventReport(
              eventId: 'event-qr-widget',
              eventTitle: 'فعالية اختبارية',
              sessionCount: 1,
              registrationCount: 1,
              attendedParticipantCount: 0,
              attendanceCheckInCount: 0,
              attendees: [],
            );
          }),
          organizerOperationalSummaryProvider.overrideWith((ref) async {
            summaryBuilds++;
            return const OrganizerOperationalSummary(
              totalEvents: 1,
              upcomingEvents: [],
              totalRegistrations: 1,
              totalCheckIns: 0,
              lowCapacityEvents: [],
            );
          }),
        ],
      ),
    );
    await _pumpFrames(tester);
    final container = ProviderScope.containerOf(
      tester.element(find.byType(QrScannerPage)),
    );
    final reportSubscription = container.listen(reportProvider, (_, _) {});
    final summarySubscription = container.listen(
      organizerOperationalSummaryProvider,
      (_, _) {},
    );
    addTearDown(reportSubscription.close);
    addTearDown(summarySubscription.close);
    await container.read(reportProvider.future);
    await container.read(organizerOperationalSummaryProvider.future);
    expect(reportBuilds, 1);
    expect(summaryBuilds, 1);

    await tester.tap(find.text('إرسال payload'));
    await _pumpFrames(tester);
    await tester.tap(find.byKey(const Key('confirm-attendance')));
    await _pumpFrames(tester);

    expect(find.text('تم التحقق بنجاح'), findsOneWidget);
    await container.read(reportProvider.future);
    await container.read(organizerOperationalSummaryProvider.future);
    expect(reportBuilds, greaterThanOrEqualTo(2));
    expect(summaryBuilds, greaterThanOrEqualTo(2));
  });

  testWidgets('screen 17 success golden captures a validated check-in', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final checkIn = _FakeCheckIn();
    await tester.pumpWidget(
      _page(
        payload: 'smart-event://ticket?nonce=nonce-qr-widget-valid',
        checkIn: checkIn,
      ),
    );
    await _pumpFrames(tester);
    await tester.tap(find.text('إرسال payload'));
    await _pumpFrames(tester);
    await tester.tap(find.byKey(const Key('confirm-attendance')));
    await _pumpFrames(tester);

    expect(find.text('تم التحقق بنجاح'), findsOneWidget);
    await expectLater(
      find.byType(QrScannerPage),
      matchesGoldenFile('../../goldens/screen_17_success.png'),
    );
  });

  testWidgets('screen 17 confirmation golden shows data before check-in', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final checkIn = _FakeCheckIn();
    await tester.pumpWidget(
      _page(
        payload: 'smart-event://ticket?nonce=nonce-qr-widget-valid',
        checkIn: checkIn,
      ),
    );
    await _pumpFrames(tester);
    await tester.tap(find.text('إرسال payload'));
    await _pumpFrames(tester);

    expect(find.text('تأكيد تسجيل الحضور'), findsOneWidget);
    expect(checkIn.calls, 0);
    expect(checkIn.attendanceWrites, 0);
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../../goldens/screen_17_confirmation.png'),
    );
  });

  testWidgets('screen 17 rejected scan golden captures the real error state', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final checkIn = _FakeCheckIn();
    await tester.pumpWidget(_page(payload: 'not a valid qr', checkIn: checkIn));
    await _pumpFrames(tester);
    await tester.tap(find.text('إرسال payload'));
    await _pumpFrames(tester);

    expect(find.text('رمز QR غير صالح.'), findsOneWidget);
    await expectLater(
      find.byType(QrScannerPage),
      matchesGoldenFile('../../goldens/screen_17_rejected.png'),
    );
  });

  testWidgets('screen 17 golden uses a fixed fake camera and fixed viewport', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1.0;
    tester.view.physicalSize = const Size(390, 844);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_page(payload: null, checkIn: _FakeCheckIn()));
    await tester.pump(const Duration(milliseconds: 100));

    await expectLater(
      find.byType(QrScannerPage),
      matchesGoldenFile('../../goldens/screen_17_qr_scanner.png'),
    );
  });
}
