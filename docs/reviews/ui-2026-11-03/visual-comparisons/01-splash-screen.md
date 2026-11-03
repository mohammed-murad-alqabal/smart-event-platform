# مقارنة بصرية فردية — الشاشة 01 (Splash)

## الحالة

`status=blocked`

تمت إضافة اختبار golden مستقل يستخدم صفحة الإنتاج `LoginPage`، مع `ProviderScope`، وfixture محلي صريح لحالة المستخدم المسجّل الخروج، وتحميل الخطوط عبر `test/helpers/load_app_fonts.dart`. لا يستخدم الاختبار جهازًا أو كاميرا أو أذونات مصطنعة.

## مواصفات الاختبار

- viewport: `390×844`
- `devicePixelRatio`: `1.0`
- locale: `ar`
- الصفحة الفعلية: `lib/features/auth/presentation/pages/login_page.dart`
- الاختبار: `test/visual_comparisons/screen_01_golden_test.dart`
- المرجع: `design/ui/assets/screens/01-splash-screen.png`، أبعاده `1440×2560`
- التحويل المطلوب للمرجع: قص ثابت `(left=184, top=154, width=1258, height=2476)` ثم إعادة الحجم إلى `390×844`

## نتيجة التنفيذ

تعذر تشغيل الأمرين المطلوبين (`flutter test ... --update-goldens` ثم التشغيل الثاني دون الخيار) لأن Flutter SDK غير مثبت في بيئة التنفيذ: `flutter: command not found`. لذلك لم يتم إنشاء golden أو صورة comparison، ولم يتم حساب نسبة اختلاف pixels أو MAE.

- golden: غير مولّد بسبب الحجب
- comparison side-by-side: غير مولّد بسبب الحجب
- different pixels %: `-1`
- MAE: غير محسوب

لا يمثل هذا التقرير نجاحًا بصريًا ولا يدّعي استقرار الاختبار؛ يلزم تشغيله في بيئة تحتوي Flutter SDK، ثم تنفيذ:

```bash
flutter test test/visual_comparisons/screen_01_golden_test.dart --update-goldens
flutter test test/visual_comparisons/screen_01_golden_test.dart
```

بعد ذلك تُطبّع صورة المرجع بالقص وإعادة الحجم المحددين، وتُنشأ المقارنة بحيث يكون المرجع يسارًا وFlutter يمينًا، ثم تُسجّل المقاييس الفعلية هنا.

## الفروقات المتوقعة من تدقيق المصدر

- التنفيذ الحالي يعرض `LoginPage` وليس `SplashPage` التحميلية، وهو المسار الفعلي الذي يطابق شاشة الدخول المرجعية جزئيًا.
- الرأس الأخضر والانحناء السفلي والبطاقة وحقول البريد/كلمة المرور وزر الدخول والضيف موجودة في الإنتاج، لكن الأبعاد والتباعد تختلف عن المرجع.
- رابط «نسيت كلمة المرور؟» والنص الثانوي الخاص بـFirebase موجودان في الإنتاج ولا يظهران في المرجع.
- مؤشر «يعمل بدون إنترنت» أسفل الشاشة غير موجود في `LoginPage` الإنتاجية.
