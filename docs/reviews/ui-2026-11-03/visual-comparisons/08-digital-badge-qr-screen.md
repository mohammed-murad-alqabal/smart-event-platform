# مقارنة بصرية — الشاشة 08: الشارة الرقمية QR

- **screen_id:** `08`
- **المسار الإنتاجي المختبَر:** `DigitalBadgePage` من `lib/features/design/presentation/pages/live_design_pages.dart`، وهو الغلاف الإنتاجي الحالي لـ`MyTicketsPage`.
- **الاختبار:** `test/visual_comparisons/screen_08_golden_test.dart`
- **viewport:** `390×844`
- **devicePixelRatio:** `1.0`
- **الخطوط:** يستدعي الاختبار `test/helpers/load_app_fonts.dart` عبر `loadAppFonts`.
- **البيانات:** fixture محلية صريحة ثابتة تشمل مستخدم `صالح عبده`، تذكرة بحالة `issued` وnonce ثابت، فعالية `مؤتمر الذكاء الاصطناعي` بتاريخ 25 مايو 2026، وسجل حضور فارغ. لا توجد كاميرا أو أذونات مصطنعة؛ هذا اختبار widget بصري وليس اختبار جهاز.

## الحالة

`blocked`

تعذر تشغيل الاختبار لأن بيئة التنفيذ لا تحتوي على Flutter CLI: `flutter: command not found`. لذلك لم يتم تشغيل:

1. `flutter test test/visual_comparisons/screen_08_golden_test.dart --update-goldens`
2. `flutter test test/visual_comparisons/screen_08_golden_test.dart`

لم يتم إنشاء golden أو comparison زائفين. وبناءً عليه فإن `different_pixels_pct` وMAE غير متاحين (`-1` للنسبة)، ولا يوجد transform مطبق فعلياً.

## تطبيع المرجع المقصود عند توفر Flutter

المرجع هو `1440×2560`. يجب قص المستطيل الثابت `(left=184, top=154, width=1258, height=2476)` ثم إعادة الحجم إلى `390×844` قبل المقارنة مع golden الاختبار. لا يمكن حساب نسبة اختلاف pixels أو MAE قبل إنتاج صورة Flutter فعلياً.

## فروقات متوقعة من تدقيق المصدر

- صفحة الإنتاج الحالية تعرض عنوان «تذاكري» وبنية `MyTicketsPage`، بينما المرجع يعرض «بطاقة الدخول» وبطاقة شارة مخصصة.
- المرجع يتضمن تنقلًا سفلياً وعنصراً نشطاً باسم «بطاقتي»، وهو غير موجود في تنفيذ `MyTicketsPage` الحالي.
- ترتيب ومحتوى بطاقة الإنتاج يختلفان عن المرجع، بما في ذلك حالة الحضور، تعليمات المسح، القفل، وشريط «لم يُمسح بعد».
- لا يمكن تأكيد الفروق العددية أو MAE دون تشغيل الاختبار وإنتاج الصورتين.
