# اختبارات تكامل واجهة المستخدم والمزامنة

تختبر هذه الحزمة المسار الكامل داخل الذاكرة:

```text
Flutter Widget
  ↓
Riverpod ProviderScope
  ↓
LocalAppData
  ↓
SQLite FFI
  ↓
sync_operations
```

## التشغيل

```bash
flutter pub get
flutter test test/integration
```

## السيناريوهات

- ضغط «التسجيل في الفعالية» والتحقق من إنشاء التسجيل والتذكرة محلياً وإضافة عمليتين إلى الطابور.
- ضغط «حفظ الجلسة» والتحقق من تحديث واجهة الجلسات وجدول `saved_sessions` وإضافة عملية `saved_session`.
- تعذر المزامنة البعيدة والتحقق من بقاء التغييرات محلياً بحالة `failed` وقابلة لإعادة المحاولة.

لا تستخدم الاختبارات شبكة أو Firebase. تُستبدل قاعدة الإنتاج بقاعدة SQLite مؤقتة عبر `sqflite_common_ffi`، وتُستبدل جلسة المستخدم بمستخدم اختبار عبر Riverpod overrides.
