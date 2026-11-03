# المقارنة المرئية — الشاشة 16: إدارة المشاركين

- **الحالة:** `blocked`
- **صفحة الإنتاج المستخدمة:** `OrganizerAttendeesPage`
- **اختبار Widget:** `test/visual_comparisons/screen_16_golden_test.dart`
- **Viewport المقصود:** `390×844`
- **devicePixelRatio:** `1.0`
- **الخطوط:** الاختبار يستدعي `test/helpers/load_app_fonts.dart`
- **مصدر البيانات:** fixtures محلية صريحة داخل الاختبار، دون كاميرا أو أذونات مصطنعة.

## سبب الحجب

تعذر تشغيل اختبار Flutter لأن بيئة التنفيذ لا تحتوي على Flutter SDK أو الأمر `flutter`؛ ظهر الخطأ `flutter: command not found`. لذلك لم يُشغّل الاختبار مع `--update-goldens` ولم يُشغّل مرة ثانية بدونها، ولم تُنتج صورة golden أو صورة comparison. لم يتم اختلاق نجاح أو صور بديلة.

## الملفات

أُضيف الاختبار المستقل فقط إلى:

`/home/ubuntu/smart-event-platform/test/visual_comparisons/screen_16_golden_test.dart`

المساران المقصودان للملفات غير المنتجة بسبب الحجب هما:

- `/home/ubuntu/smart-event-platform/test/goldens/visual_screen_16.png`
- `/home/ubuntu/smart-event-platform/docs/reviews/ui-2026-11-03/comparisons/screen_16_reference_vs_flutter.png`

## منهج المقارنة عند توفر Flutter

يجب تشغيل:

```bash
flutter test test/visual_comparisons/screen_16_golden_test.dart --update-goldens
flutter test test/visual_comparisons/screen_16_golden_test.dart
```

ثم تطبيع المرجع `1440×2560` بقص ثابت `(left=184, top=154, right=1258, bottom=2476)` وإعادة حجمه إلى `390×844`. تُحسب نسبة اختلاف pixels وMAE مقابل golden الناتج، وتُنشأ صورة side-by-side بحيث يكون المرجع يساراً وFlutter يميناً.

## الفروقات المتوقعة من تدقيق المصدر

- غلاف الإنتاج يستخدم `DesignHeader` و`OfflineBanner` و`DesignBottomNav`، لكن بنية الصفحة لا تطابق غلاف المرجع بالكامل.
- المرجع يعرض تصدير QR جماعياً وحالات/عدادات دخول وبطاقات مشاركين أكثر تفصيلاً، بينما الإنتاج يعرض تصدير CSV وبطاقات `ListTile`.
- المرجع يعرض زر `عرض QR` لكل مشارك وأوقات الدخول، وهما غير موجودين في صفحة الإنتاج الحالية.
- المرجع يستخدم بطاقات وإحصاءات وتوزيعاً بصرياً مختلفاً عن `DropdownButtonFormField` و`SegmentedButton` الحاليين.

لم تُجر أي تعديلات على `lib/` أو shared helpers أو التقارير المشتركة.
