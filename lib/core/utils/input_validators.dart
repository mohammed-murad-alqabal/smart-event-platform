abstract final class InputValidators {
  static bool isPositiveCapacity(int value) => value > 0;
  static bool isRatingValid(int value) => value >= 1 && value <= 5;

  static String? email(String? value) {
    final email = value?.trim() ?? '';
    if (email.isEmpty) return 'أدخل البريد الإلكتروني.';
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return 'أدخل بريداً إلكترونياً صحيحاً.';
    }
    return null;
  }

  static String? password(String? value) {
    if (value == null || value.isEmpty) return 'أدخل كلمة المرور.';
    if (value.length < 8) return 'يجب ألا تقل كلمة المرور عن 8 أحرف.';
    return null;
  }
}
