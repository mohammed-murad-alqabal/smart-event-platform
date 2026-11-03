# مقارنة مرئية — الشاشة 25: تذاكري

- **الحالة:** `blocked`
- **صفحة الإنتاج المختبرة:** `MyTicketsPage` من `lib/features/tickets/presentation/pages/my_tickets_page.dart`
- **الاختبار:** `test/visual_comparisons/screen_25_golden_test.dart`
- **الـ viewport:** 390×844 logical/physical pixels، و`devicePixelRatio = 1.0`
- **الخطوط:** الاختبار يستدعي `loadAppFonts` من `test/helpers/load_app_fonts.dart`
- **البيانات:** fixture محلية صريحة تضم تذكرة نشطة وتذكرة سابقة وفعاليتيهما ومستخدم مشارك وسجل حضور فارغ. لا توجد كاميرا أو أذونات أو Firebase أو شبكة أو SQLite فعلية.

## ما تم إنجازه

أُضيف اختبار Widget مستقل يستعمل صفحة الإنتاج `MyTicketsPage` نفسها، ويحقن `currentTicketsProvider` و`ticketEventProvider` و`currentUserProvider` و`participantAttendanceProvider` بقيم fixture ثابتة. يثبت الاختبار وجود قسمَي «تذاكر نشطة» و«فعاليات سابقة»، ويطلب golden إلى `test/goldens/visual_screen_25.png`.

## التشغيل

تمت محاولة التشغيل بالترتيب المطلوب:

```text
flutter test test/visual_comparisons/screen_25_golden_test.dart --update-goldens
flutter test test/visual_comparisons/screen_25_golden_test.dart
```

فشل الأمران قبل بدء Flutter لأن بيئة التنفيذ لا تحتوي executable باسم `flutter`:

```text
bash: flutter: command not found
```

لذلك لم يُنتج golden، ولم تُنتج صورة side-by-side، ولم يمكن إثبات استقرار الاختبار أو حساب نسبة اختلاف pixels وMAE. لم يتم إنشاء صورة بديلة أو صورة اصطناعية.

## التطبيع والحساب المقصودان عند توفر Flutter

المرجع `design/ui/assets/screens/25-my-tickets.png` حجمه 1440×2560. يجب قصه بالتحويل الثابت `(left=184, top=154, width=1258, height=2476)` ثم إعادة حجمه إلى 390×844. بعد إنتاج golden، توضع صورة المرجع المطبع يساراً ولقطة Flutter يميناً في `docs/reviews/ui-2026-11-03/comparisons/screen_25_reference_vs_flutter.png`، وتحسب نسبة pixels المختلفة وMAE على الصورتين المطبعَتين بنفس الأبعاد. لم تُحسب القيم، لذا قيمة `different_pixels_pct` في النتيجة هي `-1`.

## الفجوات المتوقعة من التدقيق

وفق تدقيق الشاشة، التنفيذ الحالي ليس مطابقاً تماماً لتكوين المرجع: توجد فروق محتملة في الرأس/الخلفية، شكل وتوزيع بطاقات القصاصة، تصنيف النشطة والسابقة، شريط التنقل السفلي، وبنية عناصر التصدير والتفاصيل. لم تُعدّل هذه الفجوات لأن المطلوب كان إضافة اختبار مستقل فقط.
