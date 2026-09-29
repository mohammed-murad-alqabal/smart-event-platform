import 'package:flutter_test/flutter_test.dart';

import '../../../lib/features/contacts/data/services/business_card_ocr_service.dart';

void main() {
  test('يستخرج الحقول الأساسية من نص بطاقة عمل إنجليزية', () {
    final draft = BusinessCardOcrService.extractFields(
      'Sara Ahmed\nProduct Manager\nSmart Labs\nsara@smartlabs.test\n+967 777 123 456',
    );
    expect(draft.name, 'Sara Ahmed');
    expect(draft.company, 'Product Manager');
    expect(draft.email, 'sara@smartlabs.test');
    expect(draft.phone, '+967 777 123 456');
  });

  test('يبقي النص الخام ويترك الحقول الفارغة للمراجعة اليدوية', () {
    final draft = BusinessCardOcrService.extractFields(
      'محمد مراد\nشركة الابتكار',
    );
    expect(draft.rawText, contains('محمد مراد'));
    expect(draft.name, 'محمد مراد');
    expect(draft.company, 'شركة الابتكار');
    expect(draft.email, isEmpty);
    expect(draft.phone, isEmpty);
  });
}
