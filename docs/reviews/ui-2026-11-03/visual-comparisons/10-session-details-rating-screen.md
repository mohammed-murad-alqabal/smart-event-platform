# مقارنة مرئية — الشاشة 10: تفاصيل الجلسة والتقييم

## الحالة

`status: rendered`

تم التقاط الصفحة الإنتاجية الفعلية `SessionDetailsPage` ببيانات fixture محلية صريحة داخل اختبار Widget مستقل. لم تُستخدم بيانات جهاز أو كاميرا أو أذونات مصطنعة؛ لا توجد حاجة لها في هذه الشاشة.

## الاختبار

- الاختبار: `test/visual_comparisons/screen_10_golden_test.dart`
- الصفحة الإنتاجية: `lib/features/program/presentation/pages/session_details_page.dart`
- viewport: `390×844`
- devicePixelRatio: `1.0`
- الخطوط: عبر `test/helpers/load_app_fonts.dart`
- fixture: جلسة `session-golden-10` وفعالية `event-golden-10` مع overrides صريحة لـ `eventProvider` و`sessionRatingStatusProvider` و`savedSessionControllerProvider`.
- تشغيل التحديث: `flutter test test/visual_comparisons/screen_10_golden_test.dart --update-goldens` — نجح (`+1: All tests passed`).
- تشغيل التحقق دون تحديث: `flutter test test/visual_comparisons/screen_10_golden_test.dart` — نجح (`+1: All tests passed`).

## تطبيع المرجع والقياس

المرجع الأصلي 1440×2560. استُخدم القص الثابت بصيغة `(left, top, width, height)`:

`(184, 154, 1258, 2476)`

ثم أُعيد الحجم باستخدام Lanczos إلى 390×844. قورنت مصفوفة RGB الناتجة مع golden الإنتاجي بنفس المقاس.

- different pixels: **96.17450480009721%**
- MAE على قنوات RGB: **51.36333596629805**
- صورة المقارنة: المرجع يساراً وFlutter يميناً.

## الفروقات الرئيسية

1. المرجع يعرض صورة/بطاقة المتحدث («د. أحمد علي» مع نبذة)، بينما `SessionDetailsPage` الإنتاجية لا تجلب أو تعرض `Speaker`؛ تعرض عنوان الجلسة والوصف مباشرة.
2. المرجع يحتوي بطاقة معلومات ثلاثية للقاعة والتاريخ والوقت مع أيقونات، بينما الإنتاج يعرض metadata على شكل شرائح تشمل التاريخ والوقت والسعة، ثم زر الفعالية المرتبطة.
3. المرجع يعرض نموذج تقييم مضمّناً بخمس نجوم (أربع ممتلئة وواحدة فارغة)، حقل ملاحظات وزر «إرسال التقييم». الإنتاج يعرض حالة الحضور وزر «قيّم الجلسة» الذي يفتح حواراً منفصلاً؛ لا يوجد حقل ملاحظات محفوظ في عقد التقييم الحالي.
4. المرجع يستخدم زر «إضافة لجدولي» بتنسيق وأيقونة مختلفين، بينما الإنتاج يستخدم «إضافة إلى جدولي» كزر ممتد، مع حالة حفظ محلية.
5. الرأس وشريط التنقل السفلي موجودان في الإنتاج، لكن الأحجام والمسافات والتكوين العام للبطاقات تختلف بوضوح عن المرجع؛ لذلك تعكس نسبة الاختلاف فجوة تصميمية كبيرة وليست مشكلة golden عابرة.

## الملفات الناتجة

- `test/goldens/visual_screen_10.png`
- `docs/reviews/ui-2026-11-03/comparisons/screen_10_reference_vs_flutter.png`
