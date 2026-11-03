# المقارنة البصرية — الشاشة 20 «تصدير التقارير»

**screen_id:** `20`

**status:** `blocked`

## الاختبار

أُضيف اختبار Widget مستقل إلى `test/visual_comparisons/screen_20_golden_test.dart`. الاختبار يستخدم `OrganizerReportsPage` الإنتاجية مباشرة، ولا يعدل أي ملف إنتاجي أو helper مشترك. بيانات الفعالية والتقرير وسجل الحضور معرفة صراحة داخل الاختبار كـ local fixtures، ومزودات Riverpod الثلاثة (`organizerEventsProvider` و`organizerEventReportProvider` و`organizerAttendanceLogProvider`) مستبدلة بهذه البيانات فقط. لا توجد كاميرا أو أذونات مصطنعة في هذه الشاشة.

الاختبار يضبط viewport على `390×844` و`devicePixelRatio=1.0` ويستدعي `test/helpers/load_app_fonts.dart` لتحميل NotoSansArabic وRoboto وMaterial Icons.

## التشغيل

تعذر تشغيل الأمرين المطلوبين:

```text
flutter test --update-goldens test/visual_comparisons/screen_20_golden_test.dart
flutter test test/visual_comparisons/screen_20_golden_test.dart
```

السبب المباشر: بيئة sandbox الحالية لا تحتوي على الأمرين `flutter` و`dart` (`flutter: command not found` و`dart: command not found`). لذلك لم يتم الادعاء بنجاح الاختبار، ولم تُنشأ صورة golden أو صورة مقارنة مصطنعة.

## الصور والقياس

المرجع الأصلي هو `design/ui/assets/screens/20-export-reports.png` بحجم `1440×2560`. عند توفر Flutter لاحقاً، يجب تطبيع المرجع بقص ثابت `(left=184, top=154, right=1258, bottom=2476)` ثم إعادة حجمه إلى `390×844`، ووضع المرجع يساراً وgolden يميناً في المقارنة. لم تُحسب نسبة اختلاف pixels أو MAE لأن golden لم تُنتج؛ القيمة المسجلة المطلوبة هي `-1`.

المسارات المحجوزة للإخراج عند نجاح التشغيل:

- Golden: `test/goldens/visual_screen_20.png`
- المقارنة: `docs/reviews/ui-2026-11-03/comparisons/screen_20_reference_vs_flutter.png`

## الفروقات المتوقعة من تدقيق الإنتاج

- التنفيذ الحالي يعرض غلافاً إنتاجياً واحداً عند استخدام المسار المباشر، لكنه يختلف عن المرجع في تفاصيل المحتوى: فلاتر حالة التذكرة والتاريخ، وبطاقات التقرير التي تعرض قيمة سطرية، ومؤشرات الشبكة، وسجل الحضور.
- المرجع يعرض أربع بطاقات مختصرة ثم زري PDF وExcel، بينما الصفحة الإنتاجية الحالية تعرض PDF فعلياً وCSV وJSON؛ لا يوجد Excel فعلي.
- المرجع يعرض حجم التقرير، بينما التنفيذ الحالي لا يحسب حجم الملف.
- المرجع لا يمكن إثبات مطابقته بكسلياً قبل تشغيل renderer؛ لا توجد نتيجة image comparison في هذه المحاولة.
