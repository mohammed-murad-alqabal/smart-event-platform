import 'package:flutter_test/flutter_test.dart';

import '../../../lib/core/utils/input_validators.dart';

void main() {
  group('InputValidators', () {
    test('تقبل السعة الموجبة فقط', () {
      expect(InputValidators.isPositiveCapacity(1), isTrue);
      expect(InputValidators.isPositiveCapacity(0), isFalse);
      expect(InputValidators.isPositiveCapacity(-1), isFalse);
    });

    test('تقبل التقييم من نجمة إلى خمس نجوم', () {
      expect(InputValidators.isRatingValid(1), isTrue);
      expect(InputValidators.isRatingValid(5), isTrue);
      expect(InputValidators.isRatingValid(0), isFalse);
      expect(InputValidators.isRatingValid(6), isFalse);
    });
  });
}
