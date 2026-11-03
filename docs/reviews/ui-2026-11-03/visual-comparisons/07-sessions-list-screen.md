# مقارنة مرئية — الشاشة 07: قائمة الجلسات

## الحالة

`status=blocked`

تم إنشاء اختبار golden مستقل يستخدم صفحة الإنتاج `SessionsPage` مع fixture محلي صريح داخل SQLite في الذاكرة، ومستخدم مشارك وبيانات جلسات/قاعات/متحدثين ثابتة. الاختبار يضبط viewport على `390×844` و`devicePixelRatio=1.0` ويستدعي `test/helpers/load_app_fonts.dart`. لم تُستخدم كاميرا أو أذونات أو بيانات Firebase.

## الملفات

- الاختبار: `/home/ubuntu/smart-event-platform/test/visual_comparisons/screen_07_golden_test.dart`
- golden المقصود: `/home/ubuntu/smart-event-platform/test/goldens/visual_screen_07.png`
- المقارنة المقصودة: `/home/ubuntu/smart-event-platform/docs/reviews/ui-2026-11-03/comparisons/screen_07_reference_vs_flutter.png`

لم يتم إنتاج ملف golden أو صورة المقارنة لأن الاختبار لم يبدأ فعلياً.

## محاولات التشغيل

1. `flutter test test/visual_comparisons/screen_07_golden_test.dart --update-goldens`
2. `flutter test test/visual_comparisons/screen_07_golden_test.dart`

كلتا المحاولتين توقفتا قبل تشغيل Dart/Flutter برسالة النظام:

```text
bash: flutter: command not found
```

لذلك لا توجد نتيجة استقرار قابلة للإثبات، ولا يمكن حساب نسبة اختلاف pixels أو MAE. القيمة المطلوبة لـ `different_pixels_pct` هي `-1`.

## ملاحظات المقارنة

لم يُنفذ تطبيع المرجع 1440×2560 بالقص الثابت `(184,154,1258,2476)` ثم إعادة الحجم إلى `390×844`، لأن صورة Flutter لم تُنتج. لا توجد فروق بكسلية قابلة للقياس؛ الفروقات البصرية المتوقعة من تدقيق الشاشة، وليست نتيجة مقارنة منفذة، تشمل اختلاف العنوان/التنقل، غياب مرشحات التصنيف والشريط السفلي، وبنية البطاقة الحالية التي تعرض التقييم/التفاصيل بدلاً من تطابق المرجع.
