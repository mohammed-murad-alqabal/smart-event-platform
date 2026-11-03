import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as image_lib;
import 'package:path/path.dart' as path_lib;

import '../../../lib/features/contacts/data/services/business_card_ocr_service.dart';

void main() {
  test('يستخرج الاسم والبريد والهاتف من بطاقة إنجليزية ويطبع رقم الهاتف', () {
    final draft = BusinessCardOcrService.extractFields(
      'Sara Ahmed\nProduct Manager\nSmart Labs\nsara@smartlabs.test\n+967 777 123 456',
    );

    expect(draft.name, 'Sara Ahmed');
    expect(draft.company, 'Product Manager');
    expect(draft.email, 'sara@smartlabs.test');
    expect(draft.phone, '+967777123456');
  });

  test('يستخرج بطاقة عربية ويحوّل الأرقام العربية الهندية إلى ASCII', () {
    const raw =
        'محمد مراد\nشركة الابتكار\nالبريد: INFO@EXAMPLE.TEST\nجوال: +٩٦٦ (٥٠) ١٢٣-٤٥٦٧';
    final draft = BusinessCardOcrService.extractFields(raw);

    expect(draft.name, 'محمد مراد');
    expect(draft.company, 'شركة الابتكار');
    expect(draft.email, 'info@example.test');
    expect(draft.phone, '+966501234567');
    expect(draft.rawText, raw);
  });

  test('لا يتعامل مع رقم الهاتف العربي على أنه اسم الشركة', () {
    final draft = BusinessCardOcrService.extractFields(
      'مريم عبدالله\nهاتف: +٩٦٦ ٥٠ ١٢٣ ٤٥٦٧',
    );

    expect(draft.name, 'مريم عبدالله');
    expect(draft.company, isEmpty);
    expect(draft.phone, '+966501234567');
  });

  test('يحوّل الأرقام الفارسية والبادئة الدولية 00 دون تخمين رمز بلد', () {
    final draft = BusinessCardOcrService.extractFields(
      'لیلا احمدی\nشرکت نمونه\nتلفن: ۰۰۹۸ ۹۱۲ ۳۴۵ ۶۷۸۹',
    );

    expect(draft.phone, '+989123456789');
    expect(
      BusinessCardOcrService.normalizePhoneNumber('٠٥٠١٢٣٤٥٦٧'),
      '0501234567',
    );
    expect(BusinessCardOcrService.normalizeDigits('۱۲۳٤٥٦'), '123456');
  });

  test(
    'يزيل محارف اتجاه النص والتطويل دون تغيير الحروف أو الحركات المرئية',
    () {
      expect(
        BusinessCardOcrService.normalizeDisplayText('محمّد\u200F مـراد\u202A'),
        'محمّد مراد',
      );
    },
  );

  test('لا يخلط تاريخاً أو سنةً مع رقم هاتف', () {
    final draft = BusinessCardOcrService.extractFields(
      'مؤتمر التقنية ٢٠٢٦\nتاريخ الفعالية: ١٢/٠٣/٢٠٢٦\nشركة المستقبل',
    );

    expect(draft.phone, isEmpty);
    expect(draft.name, 'مؤتمر التقنية ٢٠٢٦');
    expect(draft.company, 'تاريخ الفعالية: ١٢/٠٣/٢٠٢٦');
  });

  test('يصحح الاتجاه ويهيئ الصورة المصغرة لتكون أوضح لـ OCR', () {
    final source = image_lib.Image(width: 320, height: 160);
    image_lib.fill(source, color: image_lib.ColorRgb8(240, 240, 240));
    final sourceBytes = Uint8List.fromList(image_lib.encodeJpg(source));

    final processedBytes = BusinessCardOcrService.preprocessImageBytes(
      sourceBytes,
    );
    final processed = image_lib.decodeImage(processedBytes);

    expect(processed, isNotNull);
    expect(processed!.width, 1600);
    expect(processed.height, 800);
  });

  test('يشغل OCR على ملف PNG مؤقت ثم يحذفه بعد التحليل', () async {
    final root = await Directory.systemTemp.createTemp(
      'business-card-ocr-test-',
    );
    final workDirectory = Directory(path_lib.join(root.path, 'work'));
    final source = File(path_lib.join(root.path, 'source.png'));
    final image = image_lib.Image(width: 640, height: 320);
    image_lib.fill(image, color: image_lib.ColorRgb8(255, 255, 255));
    await source.writeAsBytes(image_lib.encodePng(image));
    var runnerCalled = false;

    final service = BusinessCardOcrService(
      tempDirectoryProvider: () async => workDirectory,
      runner: (path) async {
        runnerCalled = true;
        final processed = File(path);
        expect(await processed.exists(), isTrue);
        expect(image_lib.decodeImage(await processed.readAsBytes()), isNotNull);
        return 'محمد مراد\nشركة الاختبار\nهاتف: +٩٦٦ ٥٠ ١٢٣ ٤٥٦٧';
      },
    );

    try {
      final draft = await service.recognizeFile(source.path);
      expect(runnerCalled, isTrue);
      expect(draft.name, 'محمد مراد');
      expect(draft.phone, '+966501234567');
      expect(await workDirectory.list().isEmpty, isTrue);
    } finally {
      await root.delete(recursive: true);
    }
  });

  test('يرفض الصور غير المدعومة قبل استدعاء محرّك OCR', () async {
    final root = await Directory.systemTemp.createTemp(
      'business-card-ocr-bad-',
    );
    final source = File(path_lib.join(root.path, 'source.bin'));
    await source.writeAsBytes([1, 2, 3, 4]);
    var runnerCalled = false;
    final service = BusinessCardOcrService(
      tempDirectoryProvider: () async => root,
      runner: (_) async {
        runnerCalled = true;
        return 'هذا النص لا يجب أن يظهر';
      },
    );

    try {
      await expectLater(
        service.recognizeFile(source.path),
        throwsFormatException,
      );
      expect(runnerCalled, isFalse);
      expect(await root.list().length, 1);
    } finally {
      await root.delete(recursive: true);
    }
  });
}
