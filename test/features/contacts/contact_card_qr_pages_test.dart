import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../lib/app/app_providers.dart';
import '../../../lib/app/app_theme.dart';
import '../../../lib/features/auth/domain/entities/user.dart';
import '../../../lib/features/contacts/data/services/contact_card_qr_codec.dart';
import '../../../lib/features/contacts/presentation/pages/contact_card_qr_pages.dart';
import '../../helpers/load_app_fonts.dart';

final _participant = User(
  id: 'contact-card-participant',
  name: 'فاطمة أحمد',
  email: 'fatima@example.test',
  phone: '+967777123456',
  role: 'participant',
  createdAt: DateTime.utc(2026, 1, 1),
);

class _FakeCamera extends StatefulWidget {
  const _FakeCamera({required this.onDetect, required this.payload});

  final ValueChanged<BarcodeCapture> onDetect;
  final String payload;

  @override
  State<_FakeCamera> createState() => _FakeCameraState();
}

class _FakeCameraState extends State<_FakeCamera> {
  bool _sent = false;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: const Color(0xFF18383B),
    child: Center(
      child: FilledButton(
        onPressed: _sent
            ? null
            : () {
                setState(() => _sent = true);
                widget.onDetect(
                  BarcodeCapture(barcodes: [Barcode(rawValue: widget.payload)]),
                );
              },
        child: const Text('إرسال بطاقة'),
      ),
    ),
  );
}

Widget _app(Widget home) => ProviderScope(
  overrides: [currentUserProvider.overrideWith((ref) async => _participant)],
  child: MaterialApp(theme: AppTheme.light(), home: home),
);

Future<void> _pumpFrames(WidgetTester tester) async {
  for (var index = 0; index < 6; index++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(loadAppFonts);

  testWidgets('لا ينشئ رمز مشاركة قبل الموافقة ويشارك الحقول المحددة فقط', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(480, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(_app(const MyContactCardPage()));
    await _pumpFrames(tester);
    expect(find.byKey(const Key('my-contact-card-qr')), findsNothing);
    expect(find.text(_participant.email), findsNothing);
    expect(find.text(_participant.phone), findsNothing);
    expect(
      find.text('لن يُضمَّن في رمز QR إلا عند اختياره والموافقة.'),
      findsNWidgets(2),
    );

    final shareButton = tester.widget<FilledButton>(
      find.byKey(const Key('create-contact-card-qr')),
    );
    expect(shareButton.onPressed, isNull);

    final emailOption = find.text('مشاركة البريد الإلكتروني');
    await tester.ensureVisible(emailOption);
    await tester.tap(emailOption);
    await tester.pump();
    final consent = find.byKey(const Key('contact-share-consent'));
    await tester.ensureVisible(consent);
    await tester.tap(consent);
    await tester.pump();

    final phoneOption = find.text('مشاركة رقم الهاتف');
    await tester.ensureVisible(phoneOption);
    await tester.tap(phoneOption);
    await tester.pump();
    expect(
      tester.widget<CheckboxListTile>(consent).value,
      isFalse,
      reason: 'تغيير الحقول يلغي الموافقة السابقة على المجموعة القديمة.',
    );
    expect(
      tester
          .widget<FilledButton>(find.byKey(const Key('create-contact-card-qr')))
          .onPressed,
      isNull,
    );
    await tester.tap(phoneOption);
    await tester.pump();
    await tester.ensureVisible(consent);
    await tester.tap(consent);
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('create-contact-card-qr')));
    await tester.tap(find.byKey(const Key('create-contact-card-qr')));
    await tester.pump();

    expect(find.byType(QrImageView), findsOneWidget);
    final qr = tester.widget<ContactCardQrDisplay>(
      find.byKey(const Key('my-contact-card-qr')),
    );
    final payload = ContactCardQrCodec.decode(qr.encodedPayload);
    expect(payload.email, _participant.email);
    expect(payload.phone, isEmpty);
    expect(find.textContaining('ينتهي الرمز عند'), findsOneWidget);
    expect(find.text(_participant.name), findsOneWidget);
    expect(find.text(_participant.email), findsNothing);
    expect(find.text(_participant.phone), findsNothing);
  });

  testWidgets('لا يحفظ QR الوارد قبل تأكيد المستلم ويحفظه بعد القبول', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(480, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    ContactCardQrPayload? saved;
    final encoded = ContactCardQrCodec.encode(
      name: 'مشارك زائر',
      company: 'شركة اختبار',
      email: 'visitor@example.test',
      phone: '+967777000001',
    );
    final page = ContactCardScannerPage(
      cameraBuilder: (context, onDetect) =>
          _FakeCamera(onDetect: onDetect, payload: encoded),
      saveHandler: (payload) async {
        saved = payload;
      },
    );
    await tester.pumpWidget(_app(page));
    await _pumpFrames(tester);
    await tester.tap(find.text('إرسال بطاقة'));
    await _pumpFrames(tester);

    expect(find.text('مراجعة بطاقة الاتصال'), findsOneWidget);
    expect(find.text('مشارك زائر'), findsOneWidget);
    expect(saved, isNull);

    await tester.tap(find.byKey(const Key('save-contact-card')));
    await _pumpFrames(tester);
    expect(saved?.name, 'مشارك زائر');
    expect(saved?.email, 'visitor@example.test');
    expect(
      find.text('تم حفظ جهة الاتصال محلياً على هذا الجهاز.'),
      findsOneWidget,
    );
  });

  testWidgets('إلغاء استيراد بطاقة QR لا يستدعي الحفظ', (tester) async {
    tester.view.physicalSize = const Size(480, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    var saveCalls = 0;
    final encoded = ContactCardQrCodec.encode(name: 'مشارك آخر');
    await tester.pumpWidget(
      _app(
        ContactCardScannerPage(
          cameraBuilder: (context, onDetect) =>
              _FakeCamera(onDetect: onDetect, payload: encoded),
          saveHandler: (_) async {
            saveCalls++;
          },
        ),
      ),
    );
    await _pumpFrames(tester);
    await tester.tap(find.text('إرسال بطاقة'));
    await _pumpFrames(tester);
    await tester.tap(find.byKey(const Key('cancel-contact-card')));
    await _pumpFrames(tester);

    expect(saveCalls, 0);
    expect(find.text('أُلغي الاستيراد؛ لم تُحفظ أي بيانات.'), findsOneWidget);
  });

  testWidgets('يرفض بطاقة جهة اتصال منتهية قبل عرضها للمستلم', (tester) async {
    tester.view.physicalSize = const Size(480, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    final expired = ContactCardQrCodec.encode(
      name: 'مشارك قديم',
      now: DateTime.now().toUtc().subtract(const Duration(minutes: 11)),
    );
    var saveCalls = 0;
    await tester.pumpWidget(
      _app(
        ContactCardScannerPage(
          cameraBuilder: (context, onDetect) =>
              _FakeCamera(onDetect: onDetect, payload: expired),
          saveHandler: (_) async {
            saveCalls++;
          },
        ),
      ),
    );
    await _pumpFrames(tester);
    await tester.tap(find.text('إرسال بطاقة'));
    await _pumpFrames(tester);

    expect(
      find.text('انتهت صلاحية بطاقة الاتصال؛ اطلب رمزاً جديداً.'),
      findsOneWidget,
    );
    expect(find.text('مراجعة بطاقة الاتصال'), findsNothing);
    expect(saveCalls, 0);
  });
}
