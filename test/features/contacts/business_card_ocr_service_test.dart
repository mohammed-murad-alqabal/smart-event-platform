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

  test('يعطي أولوية لمخرجات تمرير البريد والهاتف المقيد بالأحرف', () {
    final draft = BusinessCardOcrService.extractFields(
      'ليلى أحمد\nشركة المدار\nالبريد تعذر قراءته\nالهاتف تعذر قراءته',
      emailText: 'contact @ almadar . example',
      phoneText: '٠٠٩٦٦ ٥٠ ١٢٣ ٤٥٦٧',
    );

    expect(draft.name, 'ليلى أحمد');
    expect(draft.email, 'contact@almadar.example');
    expect(draft.phone, '+966501234567');
    expect(draft.rawText, contains('البريد تعذر قراءته'));
  });

  test('يحافظ على نتائج المرور الكامل إذا أخفقت تمريرات الحقول', () {
    final draft = BusinessCardOcrService.extractFields(
      'Sara Ahmed\nSmart Labs\nEmail: sara@smartlabs.test\nPhone: +1 415 555 2671',
      emailText: '',
      phoneText: '',
    );

    expect(draft.email, 'sara@smartlabs.test');
    expect(draft.phone, '+14155552671');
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
    final calls = <({String language, Map<String, String> args})>[];

    final service = BusinessCardOcrService(
      tempDirectoryProvider: () async => workDirectory,
      runner: (path, {required language, required args}) async {
        calls.add((language: language, args: args));
        final processed = File(path);
        expect(await processed.exists(), isTrue);
        expect(image_lib.decodeImage(await processed.readAsBytes()), isNotNull);
        if (args.containsKey('tessedit_char_whitelist')) {
          return language == 'eng' ? 'info@example.test' : '+٩٦٦ ٥٠ ١٢٣ ٤٥٦٧';
        }
        return 'محمد مراد\nشركة الاختبار';
      },
    );

    try {
      final draft = await service.recognizeFile(source.path);
      expect(calls, hasLength(3));
      expect(calls[0].language, 'ara+eng');
      expect(calls[0].args['psm'], '11');
      expect(calls[0].args['reset_engine'], '1');
      expect(calls[1].language, 'eng');
      expect(calls[1].args['load_system_dawg'], 'false');
      expect(calls[1].args['tessedit_char_whitelist'], contains('@'));
      expect(calls[2].language, 'ara+eng');
      expect(calls[2].args['tessedit_char_whitelist'], contains('٠١٢٣٤٥٦٧٨٩'));
      expect(draft.name, 'محمد مراد');
      expect(draft.phone, '+966501234567');
      expect(draft.email, 'info@example.test');
      expect(await workDirectory.list().isEmpty, isTrue);
    } finally {
      await root.delete(recursive: true);
    }
  });

  test(
    'يستخدم قراءة البطاقة الكاملة إذا فشل OCR المقيد للهاتف أو البريد',
    () async {
      final root = await Directory.systemTemp.createTemp(
        'business-card-ocr-fallback-',
      );
      final source = File(path_lib.join(root.path, 'source.png'));
      final image = image_lib.Image(width: 640, height: 320);
      image_lib.fill(image, color: image_lib.ColorRgb8(255, 255, 255));
      await source.writeAsBytes(image_lib.encodePng(image));
      var calls = 0;

      final service = BusinessCardOcrService(
        tempDirectoryProvider: () async => root,
        runner: (_, {required language, required args}) async {
          calls++;
          if (args.containsKey('tessedit_char_whitelist')) {
            throw StateError('secondary OCR pass unavailable');
          }
          return 'Sara Ahmed\nSmart Labs\nsara@smartlabs.test\n+1 415 555 2671';
        },
      );

      try {
        final draft = await service.recognizeFile(source.path);
        expect(calls, 3);
        expect(draft.email, 'sara@smartlabs.test');
        expect(draft.phone, '+14155552671');
        expect(
          await root.list().where((file) => file.path.endsWith('.png')).length,
          1,
        );
      } finally {
        await root.delete(recursive: true);
      }
    },
  );

  test('يرفض الصور غير المدعومة قبل استدعاء محرّك OCR', () async {
    final root = await Directory.systemTemp.createTemp(
      'business-card-ocr-bad-',
    );
    final source = File(path_lib.join(root.path, 'source.bin'));
    await source.writeAsBytes([1, 2, 3, 4]);
    var runnerCalled = false;
    final service = BusinessCardOcrService(
      tempDirectoryProvider: () async => root,
      runner: (_, {required language, required args}) async {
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
