# مقارنة مرئية — الشاشة 22: حالة العمل دون اتصال

- **الحالة:** `blocked`
- **صفحة الإنتاج المختبرة:** `OfflineStatusPage` من `lib/features/design/presentation/pages/live_design_pages.dart`
- **الاختبار:** `test/visual_comparisons/screen_22_golden_test.dart`
- **الـ viewport المقصود:** 390×844 logical/physical pixels، و`devicePixelRatio = 1.0`
- **الخطوط:** الاختبار يستدعي `loadAppFonts` من `test/helpers/load_app_fonts.dart`
- **البيانات:** fixture محلية صريحة؛ مستخدم guest، وحالة `SyncSnapshot(localOnly, pendingCount: 3)`، دون شبكة أو جهاز فعلي.

## ما تم إنجازه

أُضيف اختبار Widget مستقل يستعمل صفحة الإنتاج نفسها، ويضبط viewport وdevicePixelRatio المطلوبين، ويثبت النصوص الأساسية والعداد المحلي، ثم يطلب golden عبر `matchesGoldenFile` إلى `test/goldens/visual_screen_22.png`.

## التشغيل

تمت محاولة التشغيل بالترتيب المطلوب:

```text
flutter test test/visual_comparisons/screen_22_golden_test.dart --update-goldens
flutter test test/visual_comparisons/screen_22_golden_test.dart
```

فشل الأمران قبل بدء Flutter لأن بيئة التنفيذ لا تحتوي executable باسم `flutter`:

```text
bash: flutter: command not found
```

لذلك لم يُنتج golden، ولم يُنتج side-by-side comparison، ولم يمكن إثبات الاستقرار أو حساب اختلاف pixels/MAE. لم يتم إنشاء صور بديلة أو صورة اصطناعية.

## التطبيع المقصود عند توفر Flutter

يجب قص المرجع الأصلي 1440×2560 بالمستطيل الثابت `(left=184, top=154, width=1258, height=2476)` ثم إعادة حجمه إلى 390×844. بعد إنتاج golden، تُوضع صورة المرجع المطبع يساراً ولقطة Flutter يميناً في `docs/reviews/ui-2026-11-03/comparisons/screen_22_reference_vs_flutter.png`، وتحسب نسبة pixels المختلفة وMAE على الصورتين المطبعَتين بنفس الأبعاد.

## الفجوات المتوقعة من تدقيق الشاشة

صفحة الإنتاج الحالية ليست نسخة مطابقة للمرجع: تستخدم عنوان «حالة البيانات المحلية»، وتعرض بطاقة حالة/طابور محلياً، ولا تعرض بطاقة Offline البرتقالية الكاملة، ملخص البيانات المحلية، شريط التنقل السفلي، أو مزامنة سحابية فعلية. هذه الفجوات موثقة في تدقيق الشاشة، ولم تُعالج لأن المطلوب كان اختباراً مستقلاً فقط وعدم تعديل مصدر الإنتاج.
